import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import PhotoCraftCore

/// Bundled inference runs locally and shares one model between the editor and automation.
actor RawSkyMaskDetector {
  static let shared = RawSkyMaskDetector()
  private static let side = 384
  private var model: MLModel?

  func mask(in image: Surface) throws -> SelectionMask {
    guard let coverage = try maskIfDetected(in: image) else {
      throw CraftError.invalid("No sky was detected in this photo.")
    }
    return coverage
  }

  func maskIfDetected(in image: Surface) throws -> SelectionMask? {
    try Task.checkCancellation()
    let model = try loadedModel()
    let input = try Self.inputBuffer(RasterIO.displayImage(image))
    let features = try MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: input)])
    let output = try model.prediction(from: features)
    try Task.checkCancellation()
    guard let buffer = output.featureValue(for: "sky")?.imageBufferValue else {
      throw CraftError.unavailable("The sky model did not return a mask.")
    }
    let probabilities = try Self.probabilities(in: buffer)
    guard probabilities.contains(where: { $0 >= 0.5 }) else { return nil }
    return try SkySelection.refineModelMask(image, side: Self.side, probabilities: probabilities)
  }

  private func loadedModel() throws -> MLModel {
    if let model { return model }
    var url = Bundle.main.url(forResource: "SkySegSmall", withExtension: "mlmodelc")
      ?? Bundle(for: RawSkyMaskDetector.self).url(forResource: "SkySegSmall", withExtension: "mlmodelc")
    #if SWIFT_PACKAGE
    if url == nil, let source = Bundle.module.url(forResource: "SkySegSmall", withExtension: "mlpackage") {
      url = try MLModel.compileModel(at: source)
    }
    #endif
    guard let url else { throw CraftError.unavailable("The local sky model is unavailable.") }
    let configuration = MLModelConfiguration()
    configuration.computeUnits = .all
    let loaded = try MLModel(contentsOf: url, configuration: configuration)
    let description = loaded.modelDescription
    guard let input = description.inputDescriptionsByName["image"]?.imageConstraint,
          input.pixelsWide == Self.side, input.pixelsHigh == Self.side,
          input.pixelFormatType == kCVPixelFormatType_32BGRA,
          let output = description.outputDescriptionsByName["sky"]?.imageConstraint,
          output.pixelsWide == Self.side, output.pixelsHigh == Self.side,
          output.pixelFormatType == kCVPixelFormatType_OneComponent16Half
    else { throw CraftError.unavailable("The local sky model has an unsupported image format.") }
    model = loaded
    return loaded
  }

  private static func inputBuffer(_ image: CGImage) throws -> CVPixelBuffer {
    var pixelBuffer: CVPixelBuffer?
    guard CVPixelBufferCreate(nil, side, side, kCVPixelFormatType_32BGRA, nil, &pixelBuffer) == kCVReturnSuccess,
          let pixelBuffer, CVPixelBufferLockBaseAddress(pixelBuffer, []) == kCVReturnSuccess
    else { throw CraftError.unavailable("Could not prepare the sky model's input image.") }
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
    guard let bitmap = CGContext(data: CVPixelBufferGetBaseAddress(pixelBuffer), width: side, height: side,
      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer), space: try RasterIO.colorSpace(),
      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    else { throw CraftError.unavailable("Could not prepare the sky model's input image.") }
    bitmap.interpolationQuality = .high
    bitmap.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    return pixelBuffer
  }

  private static func probabilities(in buffer: CVPixelBuffer) throws -> [Float] {
    guard CVPixelBufferGetWidth(buffer) == side, CVPixelBufferGetHeight(buffer) == side,
          CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent16Half,
          CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess
    else { throw CraftError.unavailable("The sky model returned an unsupported mask.") }
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let data = CVPixelBufferGetBaseAddress(buffer) else {
      throw CraftError.unavailable("The sky model returned an empty mask.")
    }
    let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
    var result = [Float]()
    result.reserveCapacity(side * side)
    for y in 0..<side {
      try Task.checkCancellation()
      let row = data.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt16.self)
      for x in 0..<side { result.append(OpenEXR.halfValue(row[x])) }
    }
    return result
  }
}
