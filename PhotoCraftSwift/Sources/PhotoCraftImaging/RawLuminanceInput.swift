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
    let extent = image.extent
    let width = Int(extent.width), height = Int(extent.height)
    let stride = MemoryLayout<Float>.stride
    let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space, .cacheIntermediates: false])
    let rowsPerBand = max(1, min(64, 1_048_576 / width))
    var top = 0
    var bottom = 0
    var band = [Float](repeating: 0, count: width * rowsPerBand * 4)
    let storage = try FileBackedSource.retain(byteCount: width * height * stride) { offset, count in
      try Task.checkCancellation()
      let start = offset / stride
      let limit = start + count / stride
      var current = start
      var samples = [Float](repeating: 0, count: limit - start)
      while current < limit {
        let row = current / width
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
        let end = min(limit, bottom * width)
        for index in current..<end {
          let pixel = (index - top * width) * 4
          let alpha = band[pixel + 3]
          let brightness = 0.2126 * band[pixel] + 0.7152 * band[pixel + 1] + 0.0722 * band[pixel + 2]
          let value = alpha > 0 ? brightness / alpha : 0
          guard value.isFinite else { throw CraftError.invalid("The RAW decoder produced nonfinite luminance samples.") }
          samples[index - start] = min(1, max(0, value))
        }
        current = end
      }
      return samples.withUnsafeBytes { Data($0) }
    }
    return try CameraRawScalarPlane(width: width, height: height, storage: storage)
  }
}
