import CoreImage
import Foundation
import PhotoCraftCore

/// Retains the neutral scene before the RAW decoder applies its tone curve.
final class RawLuminanceInput: CIFilter {
  @objc dynamic var inputImage: CIImage?
  private(set) var source: CIImage?
  override var inputKeys: [String] { [kCIInputImageKey] }

  override var outputImage: CIImage? {
    if let inputImage { source = inputImage }
    return inputImage
  }

  static func pagedLuminance(_ image: CIImage) throws -> CameraRawScalarPlane {
    try pagedValues(image, components: 1) { r, g, b, alpha in
      let brightness = 0.2126 * r + 0.7152 * g + 0.0722 * b
      let value = alpha > 0 ? brightness / alpha : 0
      guard value.isFinite else { throw CraftError.invalid("The RAW decoder produced nonfinite luminance samples.") }
      return SIMD3(min(1, max(0, value)), 0, 0)
    }
  }

  static func pagedColor(_ image: CIImage) throws -> RawColorSamplePlane {
    let samples = try pagedValues(image, components: 3) { r, g, b, alpha in
      guard alpha > 0 else { return .zero }
      let value = RawColorSamplePlane.perceptualColor(red: r / alpha, green: g / alpha, blue: b / alpha)
      guard value.x.isFinite, value.y.isFinite, value.z.isFinite else {
        throw CraftError.invalid("The RAW decoder produced nonfinite color samples.")
      }
      return value
    }
    return try RawColorSamplePlane(samples: samples)
  }

  private static func pagedValues(_ image: CIImage, components: Int,
    project: (Float, Float, Float, Float) throws -> SIMD3<Float>) throws -> CameraRawScalarPlane {
    let extent = image.extent
    let width = Int(extent.width), height = Int(extent.height)
    let stride = MemoryLayout<Float>.stride
    let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space, .cacheIntermediates: false])
    let rowsPerBand = max(1, min(64, 1_048_576 / width))
    var top = 0
    var bottom = 0
    var band = [Float](repeating: 0, count: width * rowsPerBand * 4)
    let storage = try FileBackedSource.retain(byteCount: width * height * components * stride) { offset, count in
      try Task.checkCancellation()
      let start = offset / stride
      let limit = start + count / stride
      var current = start
      var samples = [Float](repeating: 0, count: limit - start)
      while current < limit {
        let row = current / (width * components)
        if !(top..<bottom).contains(row) {
          top = row
          bottom = min(height, top + rowsPerBand)
          let rows = bottom - top
          let region = CGRect(x: extent.minX, y: extent.maxY - CGFloat(bottom),
            width: CGFloat(width), height: CGFloat(rows))
          try band.withUnsafeMutableBytes { buffer in
            let destination = CIRenderDestination(bitmapData: buffer.baseAddress!, width: width,
              height: rows, bytesPerRow: width * 4 * stride, format: .RGBAf)
            destination.colorSpace = space
            _ = try context.startTask(toRender: image, from: region, to: destination, at: .zero).waitUntilCompleted()
          }
        }
        let end = min(limit, bottom * width * components)
        var projected = SIMD3<Float>.zero
        for index in current..<end {
          let channel = index % components
          if channel == 0 || index == current {
            let pixel = (index / components - top * width) * 4
            projected = try project(band[pixel], band[pixel + 1], band[pixel + 2], band[pixel + 3])
          }
          samples[index - start] = projected[channel]
        }
        current = end
      }
      return samples.withUnsafeBytes { Data($0) }
    }
    return try CameraRawScalarPlane(width: width * components, height: height, storage: storage)
  }
}
