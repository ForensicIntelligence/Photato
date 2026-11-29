import AVFoundation
import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import ImageIO
import PhotoCraftCore

/// Shared input for Camera Raw depth editing. An encoded depth map is retained
/// with the recipe, so reopening it never invokes a processor or a download.
public enum CameraRawDepthIO {
  public static let maximumImageBytes = 96 * 1024 * 1024

  public struct Embedded: Sendable {
    public let map: CameraRawDepthMap
    public let width: Int
    public let height: Int
  }

  public static func embedded(in image: Data) throws -> Embedded {
    guard !image.isEmpty, image.count <= maximumImageBytes,
          let source = CGImageSourceCreateWithData(image as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
          let width = properties[kCGImagePropertyPixelWidth as String] as? Int,
          let height = properties[kCGImagePropertyPixelHeight as String] as? Int,
          (1...Surface.maxDimension).contains(width), (1...Surface.maxDimension).contains(height) else {
      throw CraftError.invalid("Choose a readable image with embedded depth.")
    }
    let orientationValue = properties[kCGImagePropertyOrientation as String] as? UInt32 ?? 1
    guard let orientation = CGImagePropertyOrientation(rawValue: orientationValue) else {
      throw CraftError.invalid("The image has an invalid orientation for depth alignment.")
    }
    let disparity = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDisparity)
    let detected = disparity ?? CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDepth)
    guard let data = detected as? [AnyHashable: Any] else {
      throw CraftError.unsupported("This image has no embedded depth or disparity map.")
    }
    let depth = try AVDepthData(fromDictionaryRepresentation: data).applyingExifOrientation(orientation)
    let nearIsGreater = depth.depthDataType == kCVPixelFormatType_DisparityFloat16
      || depth.depthDataType == kCVPixelFormatType_DisparityFloat32
    let pixelType = nearIsGreater ? kCVPixelFormatType_DisparityFloat32 : kCVPixelFormatType_DepthFloat32
    let pixels = depth.converting(toDepthDataType: pixelType).depthDataMap
    let map = try read(pixels, source: .embedded, nearIsGreater: nearIsGreater, acceptsZero: false)
    let swapsAxes = orientation == .left || orientation == .leftMirrored || orientation == .right || orientation == .rightMirrored
    return Embedded(map: map, width: swapsAxes ? height : width, height: swapsAxes ? width : height)
  }

  public static var supportsLocalEstimation: Bool {
    #if arch(arm64)
    if #available(macOS 26, *) { return true }
    #endif
    return false
  }

  public static func estimate(_ image: Surface, using modelURL: URL) throws -> CameraRawDepthMap {
    guard supportsLocalEstimation else { throw CraftError.unsupported("Local depth estimation requires Apple Silicon and macOS 26 or later.") }
    let overview = try RasterPreviewRequest.overview(width: image.width, height: image.height, maximumSide: 640)
    return try estimate(RasterIO.displayImage(overview.reducing(image)), using: modelURL)
  }

  public static func estimate(_ image: CGImage, using modelURL: URL) throws -> CameraRawDepthMap {
    guard supportsLocalEstimation else { throw CraftError.unsupported("Local depth estimation requires Apple Silicon and macOS 26 or later.") }
    guard modelURL.isFileURL, ["mlpackage", "mlmodelc"].contains(modelURL.pathExtension.lowercased()) else {
      throw CraftError.invalid("Choose an Apple Depth Anything V2 Small Core ML package.")
    }
    try Task.checkCancellation()
    let config = MLModelConfiguration()
    config.computeUnits = .all
    let needsCompilation = modelURL.pathExtension.lowercased() == "mlpackage"
    let compiled = try needsCompilation ? MLModel.compileModel(at: modelURL) : modelURL
    defer { if needsCompilation { try? FileManager.default.removeItem(at: compiled) } }
    let model = try MLModel(contentsOf: compiled, configuration: config)
    guard let input = model.modelDescription.inputDescriptionsByName["image"]?.imageConstraint,
          let output = model.modelDescription.outputDescriptionsByName["depth"]?.imageConstraint,
          input.pixelFormatType == kCVPixelFormatType_32BGRA, output.pixelFormatType == kCVPixelFormatType_OneComponent16Half,
          (1...1024).contains(input.pixelsWide), (1...1024).contains(input.pixelsHigh),
          input.pixelsWide == output.pixelsWide, input.pixelsHigh == output.pixelsHigh else {
      throw CraftError.invalid("This Core ML package does not match the Depth Anything image and depth inputs.")
    }
    let buffer = try modelInput(image, width: input.pixelsWide, height: input.pixelsHigh)
    let feature = try MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: buffer)])
    try Task.checkCancellation()
    let result = try model.prediction(from: feature)
    try Task.checkCancellation()
    guard let pixels = result.featureValue(for: "depth")?.imageBufferValue else {
      throw CraftError.invalid("The model returned no depth image.")
    }
    return try read(pixels, source: .estimated, nearIsGreater: true, acceptsZero: true)
  }

  private static func read(_ pixels: CVPixelBuffer, source: CameraRawDepthMap.Source,
    nearIsGreater: Bool, acceptsZero: Bool) throws -> CameraRawDepthMap {
    let format = CVPixelBufferGetPixelFormatType(pixels)
    let half = format == kCVPixelFormatType_OneComponent16Half
    let full = format == kCVPixelFormatType_DepthFloat32 || format == kCVPixelFormatType_DisparityFloat32
    guard half || full, !CVPixelBufferIsPlanar(pixels), CVPixelBufferLockBaseAddress(pixels, .readOnly) == kCVReturnSuccess else {
      throw CraftError.invalid("The depth image has an unsupported pixel format.")
    }
    defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
    let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels), stride = CVPixelBufferGetBytesPerRow(pixels)
    guard (1...Surface.maxDimension).contains(w), (1...Surface.maxDimension).contains(h),
          stride >= w * (half ? 2 : 4), let base = CVPixelBufferGetBaseAddress(pixels) else {
      throw CraftError.invalid("Invalid depth image storage.")
    }
    let limit = CameraRawDepthMap.maximumSide
    let scale = max(1, Double(max(w,h)) / Double(limit))
    let columns = max(1, Int(Double(w) / scale)), rows = max(1, Int(Double(h) / scale))
    var raw: [Float?] = []
    raw.reserveCapacity(columns * rows)
    var minimum = Float.infinity, maximum = -Float.infinity
    for y in 0..<rows {
      try Task.checkCancellation()
      let row = base.advanced(by: ((2 * y + 1) * h / (2 * rows)) * stride)
      for x in 0..<columns {
        let column = (2 * x + 1) * w / (2 * columns)
        let value = half ? OpenEXR.halfValue(row.assumingMemoryBound(to: UInt16.self)[column])
          : row.assumingMemoryBound(to: Float.self)[column]
        if value.isFinite, value > 0 || (acceptsZero && value == 0) {
          minimum = min(minimum, value)
          maximum = max(maximum, value)
          raw.append(value)
        } else { raw.append(nil) }
      }
    }
    guard minimum.isFinite, maximum.isFinite else { throw CraftError.invalid("The depth image contains no usable samples.") }
    let span = maximum - minimum
    let relative = raw.map { value in
      value.map { sample -> Float in
        if span == 0 { return 0.5 }
        let normalized = (sample - minimum) / span
        return nearIsGreater ? 1 - normalized : normalized
      }
    }
    return try CameraRawDepthMap(width: columns, height: rows, source: source, depth: relative)
  }

  private static func modelInput(_ image: CGImage, width: Int, height: Int) throws -> CVPixelBuffer {
    var output: CVPixelBuffer?
    guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
      [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary,
      &output) == kCVReturnSuccess, let output, CVPixelBufferLockBaseAddress(output, []) == kCVReturnSuccess else {
      throw CraftError.invalid("Could not prepare the image for local depth estimation.")
    }
    defer { CVPixelBufferUnlockBaseAddress(output, []) }
    let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
    guard let base = CVPixelBufferGetBaseAddress(output), let space = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(data: base, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(output), space: space, bitmapInfo: format) else {
      throw CraftError.invalid("Could not prepare the RGB depth model input.")
    }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return output
  }
}
