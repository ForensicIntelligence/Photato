import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

enum RawMaskOverlayMode: String, CaseIterable, Codable, Sendable {
  case color, colorOnMonochrome, imageOnMonochrome, imageOnBlack, imageOnWhite, whiteOnBlack

  var title: String {
    switch self {
    case .color: "Color Overlay"
    case .colorOnMonochrome: "Color Overlay on B&W"
    case .imageOnMonochrome: "Image on B&W"
    case .imageOnBlack: "Image on Black"
    case .imageOnWhite: "Image on White"
    case .whiteOnBlack: "White on Black"
    }
  }

  var usesTint: Bool { self == .color || self == .colorOnMonochrome }
}

struct RawMaskOverlayAppearance: Codable, Equatable, Sendable {
  var mode: RawMaskOverlayMode = .color
  var rgb = 0xFF0000
  var opacity = 0.38
  var unaffected = false
  var guides = true
  var unselectedPins = false
  var automaticToggleOverlay = true

  var isValid: Bool { (0...0xFFFFFF).contains(rgb) && (0...1).contains(opacity) }

  var tint: Color {
    Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }

  /// Keep the user’s tint in sRGB, including for colors selected on wide-gamut displays.
  static func rgb(for color: Color) -> Int? {
    guard let color = NSColor(color).usingColorSpace(.sRGB) else { return nil }
    func byte(_ component: CGFloat) -> Int { Int((min(1, max(0, component)) * 255).rounded()) }
    return byte(color.redComponent) << 16 | byte(color.greenComponent) << 8 | byte(color.blueComponent)
  }

  func draw(in context: GraphicsContext, size: CGSize, photo: CGImage, alpha: CGImage) {
    let bounds = CGRect(origin: .zero, size: size)
    let mask = Image(decorative: alpha, scale: 1)
    draw(in: context, size: size, photo: photo) { context, color, opacity, inverse in
      var layer = context
      layer.clipToLayer(options: inverse ? .inverse : []) { $0.draw(mask, in: bounds) }
      layer.fill(Path(bounds), with: .color(color.opacity(opacity)))
    }
  }

  func draw(in context: GraphicsContext, size: CGSize, photo: CGImage,
    coverage: (GraphicsContext, Color, Double, Bool) -> Void) {
    let bounds = CGRect(origin: .zero, size: size)
    let frame = Path(bounds)
    switch mode {
    case .color, .colorOnMonochrome:
      if mode == .colorOnMonochrome {
        context.drawLayer { layer in
          layer.addFilter(.saturation(0))
          layer.draw(Image(decorative: photo, scale: 1), in: bounds)
        }
      }
      coverage(context, tint, opacity, unaffected)
    case .imageOnMonochrome:
      context.drawLayer { layer in
        layer.clipToLayer { coverage($0, .white, 1, !unaffected) }
        layer.addFilter(.saturation(0))
        layer.draw(Image(decorative: photo, scale: 1), in: bounds)
      }
    case .imageOnBlack, .imageOnWhite:
      coverage(context, mode == .imageOnBlack ? .black : .white, 1, !unaffected)
    case .whiteOnBlack:
      context.fill(frame, with: .color(.black))
      coverage(context, .white, 1, unaffected)
    }
  }
}

extension RawMaskOverlayAppearance {
  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    self.init(mode: try values.decode(RawMaskOverlayMode.self, forKey: .mode),
      rgb: try values.decode(Int.self, forKey: .rgb),
      opacity: try values.decode(Double.self, forKey: .opacity),
      unaffected: try values.decode(Bool.self, forKey: .unaffected),
      guides: try values.decode(Bool.self, forKey: .guides),
      unselectedPins: try values.decodeIfPresent(Bool.self, forKey: .unselectedPins) ?? false,
      automaticToggleOverlay: try values.decodeIfPresent(Bool.self, forKey: .automaticToggleOverlay) ?? true)
  }
}

struct RawMaskOverlaySelection: Equatable {
  let maskID: UUID
  let showsCoverage: Bool

  init(_ mask: RawLocalMask) {
    maskID = mask.id
    showsCoverage = !mask.adjustments.values.contains { $0 != 0 }
  }
}

enum RawMaskPreviewRaster {
  static func alpha(layout: RawGeometryLayout, size: CGSize, maximumSide: Double,
    sample: (PathPoint) -> Float) -> CGImage? {
    make(layout: layout, size: size, maximumSide: maximumSide) { source in
      let alpha = UInt8(((source.map(sample) ?? 0) * 255).rounded())
      return SIMD4(repeating: alpha)
    }
  }

  static func make(layout: RawGeometryLayout, size: CGSize, maximumSide: Double,
    pixel: (PathPoint?) -> SIMD4<UInt8>) -> CGImage? {
    guard size.width > 0, size.height > 0 else { return nil }
    let scale = min(1, maximumSide / max(size.width, size.height))
    let width = max(1, Int(ceil(size.width * scale)))
    let height = max(1, Int(ceil(size.height * scale)))
    var data = Data(count: width * height * 4)
    data.withUnsafeMutableBytes { bytes in
      let pixels = bytes.bindMemory(to: UInt8.self)
      for y in 0..<height {
        let v = (Double(y) + 0.5) / Double(height)
        for x in 0..<width {
          let u = (Double(x) + 0.5) / Double(width)
          let rgba = pixel(try? layout.source(PathPoint(u, v)))
          let offset = (y * width + x) * 4
          pixels[offset] = rgba.x
          pixels[offset + 1] = rgba.y
          pixels[offset + 2] = rgba.z
          pixels[offset + 3] = rgba.w
        }
      }
    }
    guard let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }
}

/// Displays the composed coverage behind the selected component’s editable outline.
struct RawCompoundMaskOverlay: View {
  let layout: RawGeometryLayout
  let mask: RawLocalMask
  let luminance: CameraRawScalarPlane?
  let colorPlane: RawColorSamplePlane?
  let showCoverage: Bool
  let photo: CGImage
  let appearance: RawMaskOverlayAppearance
  let showLuminanceMap: Bool
  var interactive = false

  var body: some View {
    Canvas(rendersAsynchronously: true) { context, size in
      let sensor = CGSize(width: layout.width, height: layout.height)
      guard size.width > 0, size.height > 0,
        let coverage = try? RawMaskCoverage(mask: mask, size: sensor, includesLuminance: luminance != nil,
          colorPlane: colorPlane, allowsUnfilteredBrushPreview: true)
      else { return }
      func sample(_ point: PathPoint) -> Float {
        coverage.coverage(at: point, luminance: luminance?.sample(at: point), color: colorPlane?.sample(at: point))
      }
      if showLuminanceMap {
        guard let image = RawMaskPreviewRaster.make(layout: layout, size: size, maximumSide: 512, pixel: { source in
          let opacity = UInt8(((showCoverage ? source.map(sample) ?? 0 : 0) * 97).rounded())
          let brightness = source.flatMap { luminance?.sample(at: $0) } ?? 0
          let gray = UInt8((SRGBTransfer.encoded(brightness) * Float(255 - opacity)).rounded())
          return SIMD4(gray + opacity, gray, gray, 255)
        }) else { return }
        context.draw(Image(decorative: image, scale: 1), in: CGRect(origin: .zero, size: size))
      } else if let alpha = RawMaskPreviewRaster.alpha(layout: layout, size: size,
        maximumSide: interactive ? 96 : 256, sample: sample) {
        appearance.draw(in: context, size: size, photo: photo, alpha: alpha)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
