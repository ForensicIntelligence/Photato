import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

/// Displays the composed coverage behind the selected component’s editable outline.
struct RawCompoundMaskOverlay: View {
  let layout: RawGeometryLayout
  let mask: RawLocalMask
  let luminance: CameraRawScalarPlane?
  let colorPlane: RawColorSamplePlane?
  let showCoverage: Bool
  let showLuminanceMap: Bool
  var interactive = false

  var body: some View {
    Canvas(rendersAsynchronously: true) { context, size in
      let sensor = CGSize(width: layout.width, height: layout.height)
      guard size.width > 0, size.height > 0,
        let coverage = try? RawMaskCoverage(mask: mask, size: sensor, includesLuminance: luminance != nil,
          colorPlane: colorPlane, allowsUnfilteredBrushPreview: true)
      else { return }
      let resolution: Double = showLuminanceMap ? 512 : interactive ? 96 : 192
      let scale = min(1, resolution / max(size.width, size.height))
      let width = max(1, Int(ceil(size.width * scale)))
      let height = max(1, Int(ceil(size.height * scale)))
      var pixels = Data()
      pixels.reserveCapacity(width * height * 4)
      for y in 0..<height {
        for x in 0..<width {
          let output = PathPoint((Double(x) + 0.5) / Double(width), (Double(y) + 0.5) / Double(height))
          let source = try? layout.source(output)
          let brightness = source.flatMap { luminance?.sample(at: $0) }
          let weight = showCoverage ? source.map { point in
            coverage.coverage(at: point, luminance: brightness, color: colorPlane?.sample(at: point))
          } ?? 0 : 0
          let opacity = UInt8((weight * 97).rounded())
          if showLuminanceMap {
            let gray = UInt8((SRGBTransfer.encoded(brightness ?? 0) * Float(255 - opacity)).rounded())
            pixels.append(contentsOf: [gray + opacity, gray, gray, 255])
          } else {
            pixels.append(contentsOf: [opacity, 0, 0, opacity])
          }
        }
      }
      guard let provider = CGDataProvider(data: pixels as CFData), let image = CGImage(width: width, height: height,
        bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return }
      context.draw(Image(decorative: image, scale: 1), in: CGRect(origin: .zero, size: size))
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
