import CoreGraphics
import CoreML
import Foundation
import PhotoCraftCore

/// The model covers 133 COCO labels. Keep the other labels in the competition so foreground objects
/// remain outside Landscape selections.
package struct RawLandscapeLabels: Sendable {
  package let width: Int
  package let height: Int
  fileprivate let values: [UInt8]
  package let people: RawPersonInstanceGrid
  private static let modelLabels: [RawLandscapeFeature: [Int]] = [
    .sky: [119], .snow: [105], .architecture: [82, 91, 101, 109, 110, 129],
    .vegetation: [88, 116, 125], .water: [99, 103, 113], .naturalGround: [90, 102, 126, 130],
    .artificialGround: [96, 97, 98, 100, 106, 123], .mountains: [124],
  ]

  package init(width: Int, height: Int, values: [UInt8], personIDs: [UInt8]? = nil) throws {
    guard (1...640).contains(width), (1...640).contains(height), values.count == width * height else {
      throw CraftError.invalid("The Landscape detector returned an invalid label grid.")
    }
    self.width = width
    self.height = height
    self.values = values
    people = try RawPersonInstanceGrid(width: width, height: height,
      values: personIDs ?? [UInt8](repeating: 0, count: values.count))
  }

  package var features: Set<RawLandscapeFeature> {
    let present = Set(values.map(Int.init))
    return Set(Self.modelLabels.compactMap { feature, labels in labels.contains(where: present.contains) ? feature : nil })
  }

  func samples(for features: Set<RawLandscapeFeature>, side: Int) -> [Float] {
    let ids = Set(features.flatMap { Self.modelLabels[$0] ?? [] }.map(UInt8.init))
    return (0..<side * side).map { index in
      let x = min(width - 1, Int((Double(index % side) + 0.5) * Double(width) / Double(side)))
      let y = min(height - 1, Int((Double(index / side) + 0.5) * Double(height) / Double(side)))
      return ids.contains(values[y * width + x]) ? 1 : 0
    }
  }
}

actor RawLandscapeDetector {
  static let shared = RawLandscapeDetector()
  private static let inputSide = 640
  private static let labelSide = 160
  private static let queryCount = 200
  private static let classCount = 134
  private let modelURL: URL?
  private var model: MLModel?

  init(modelURL: URL? = nil) { self.modelURL = modelURL }

  func analyze(_ source: Surface) throws -> RawLandscapeLabels {
    try Task.checkCancellation()
    let loaded = try loadedModel()
    let prepared = try Self.normalizedInput(RasterIO.displayImage(source))
    let features = try MLDictionaryFeatureProvider(dictionary: ["image": prepared.tensor])
    let output = try loaded.prediction(from: features)
    try Task.checkCancellation()
    guard let classes = output.featureValue(for: "classLogits")?.multiArrayValue,
          let masks = output.featureValue(for: "maskLogits")?.multiArrayValue,
          classes.dataType == .float32, masks.dataType == .float32,
          classes.shape.map(\.intValue) == [1, Self.queryCount, Self.classCount],
          masks.shape.map(\.intValue) == [1, Self.queryCount, Self.labelSide, Self.labelSide]
    else { throw CraftError.unavailable("The Landscape model returned an unsupported tensor.") }
    return try Self.resolve(classes: classes, masks: masks,
      width: min(Self.labelSide, (prepared.width + 3) / 4),
      height: min(Self.labelSide, (prepared.height + 3) / 4))
  }

  private func loadedModel() throws -> MLModel {
    if let model { return model }
    var url = modelURL ?? Bundle.main.url(forResource: "LandscapeSmall", withExtension: "mlmodelc")
      ?? Bundle(for: RawLandscapeDetector.self).url(forResource: "LandscapeSmall", withExtension: "mlmodelc")
    #if SWIFT_PACKAGE
    if url == nil, let source = Bundle.module.url(forResource: "LandscapeSmall", withExtension: "mlpackage") {
      url = try MLModel.compileModel(at: source)
    }
    #endif
    guard let url else { throw CraftError.unavailable("The local Landscape model is unavailable.") }
    let configuration = MLModelConfiguration()
    #if arch(x86_64)
    // Core ML's Intel MPSGraph path rejects the model's padded tensors.
    configuration.computeUnits = .cpuOnly
    #else
    configuration.computeUnits = .all
    #endif
    let model = try MLModel(contentsOf: url, configuration: configuration)
    self.model = model
    return model
  }

  private static func normalizedInput(_ image: CGImage) throws -> (tensor: MLMultiArray, width: Int, height: Int) {
    let side = inputSide, scale = Double(side) / Double(max(image.width, image.height))
    let width = min(side, max(1, Int((Double(image.width) * scale).rounded())))
    let height = min(side, max(1, Int((Double(image.height) * scale).rounded())))
    let tensor = try MLMultiArray(shape: [1, 3, NSNumber(value: side), NSNumber(value: side)], dataType: .float32)
    guard tensor.strides.map(\.intValue) == [3 * side * side, side * side, side, 1] else {
      throw CraftError.unavailable("The Landscape model has an unsupported input layout.")
    }
    let pixels = tensor.dataPointer.assumingMemoryBound(to: Float.self)
    pixels.update(repeating: 0, count: tensor.count)
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    try bytes.withUnsafeMutableBytes { data in
      guard let context = CGContext(data: data.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: try RasterIO.colorSpace(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      else { throw CraftError.unavailable("Could not prepare the Landscape model's input.") }
      context.interpolationQuality = .medium
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    let mean: [Float] = [0.485, 0.456, 0.406], deviation: [Float] = [0.229, 0.224, 0.225]
    for y in 0..<height {
      try Task.checkCancellation()
      for x in 0..<width {
        let index = (y * width + x) * 4
        for c in 0..<3 {
          pixels[c * side * side + y * side + x] = (Float(bytes[index + c]) / 255 - mean[c]) / deviation[c]
        }
      }
    }
    return (tensor, width, height)
  }

  private struct Query {
    let modelIndex: Int
    let label: UInt8
    let score: Float
  }

  private static func resolve(classes: MLMultiArray, masks: MLMultiArray, width: Int, height: Int)
    throws -> RawLandscapeLabels {
    let classData = classes.dataPointer.assumingMemoryBound(to: Float.self)
    let classStrides = classes.strides.map(\.intValue)
    let maskData = masks.dataPointer.assumingMemoryBound(to: Float.self)
    let maskStrides = masks.strides.map(\.intValue)
    var queries = [Query]()
    for q in 0..<queryCount {
      let start = q * classStrides[1]
      var maximum: Float = -.infinity, label = 0
      for c in 0..<classCount {
        let value = classData[start + c * classStrides[2]]
        if value > maximum { maximum = value; label = c }
      }
      guard label < classCount - 1, maximum.isFinite else { continue }
      var sum: Float = 0
      for c in 0..<classCount { sum += exp(classData[start + c * classStrides[2]] - maximum) }
      let score = 1 / sum
      if score > 0.8 { queries.append(Query(modelIndex: q, label: UInt8(label), score: score)) }
    }
    var winners = [Int](repeating: -1, count: width * height)
    var weighted = [Float](repeating: 0, count: winners.count)
    var original = [Int](repeating: 0, count: queries.count)
    var assigned = original
    for (index, query) in queries.enumerated() {
      try Task.checkCancellation()
      let start = query.modelIndex * maskStrides[1]
      for y in 0..<height {
        for x in 0..<width {
          let logit = maskData[start + y * maskStrides[2] + x * maskStrides[3]]
          if logit >= 0 { original[index] += 1 }
          let confidence = query.score / (1 + exp(-logit))
          let pixel = y * width + x
          if confidence > weighted[pixel] {
            weighted[pixel] = confidence
            winners[pixel] = index
          }
        }
      }
    }
    for index in winners where index >= 0 { assigned[index] += 1 }
    let accepted = original.indices.map { original[$0] > 0 && Float(assigned[$0]) >= 0.8 * Float(original[$0]) }
    var labels = [UInt8](repeating: 255, count: winners.count)
    var personIDs = [UInt8](repeating: 0, count: winners.count)
    for pixel in winners.indices {
      let index = winners[pixel]
      guard index >= 0, accepted[index], weighted[pixel] >= 0.5 * queries[index].score else { continue }
      labels[pixel] = queries[index].label
      if queries[index].label == 0 { personIDs[pixel] = UInt8(queries[index].modelIndex + 1) }
    }
    return try RawLandscapeLabels(width: width, height: height, values: labels, personIDs: personIDs)
  }
}
