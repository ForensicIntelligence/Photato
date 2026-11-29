import CoreImage

/// A display-only frame during a RAW exposure drag. Ending the drag rebuilds the full result.
actor CameraRawExposureDrag {
  private static let context = CIContext(options: [.cacheIntermediates: false])
  private let scaledInput: CIImage
  private var displayFrame: CIImage?
  private let profile: CGColorSpace
  private let originalExposure: Float

  init(image: CGImage, originalExposure: Float) {
    let source = CIImage(cgImage: image)
    let scale = min(1, 1024 / CGFloat(max(image.width, image.height)))
    scaledInput = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    profile = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
    self.originalExposure = originalExposure
  }

  func render(_ exposure: Float) -> CGImage? {
    if displayFrame == nil, let raster = Self.context.createCGImage(scaledInput, from: scaledInput.extent,
      format: .RGBA8, colorSpace: profile) {
      displayFrame = CIImage(cgImage: raster)
    }
    guard let frame = displayFrame else { return nil }
    let adjusted = frame.applyingFilter("CIExposureAdjust", parameters: [
      kCIInputEVKey: exposure - originalExposure,
    ])
    return Self.context.createCGImage(adjusted, from: frame.extent.integral, format: .RGBA8, colorSpace: profile)
  }
}
