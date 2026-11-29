import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI
import UniformTypeIdentifiers

enum CameraRawLensDepthPicker {
  static let imageTypes: [UTType] = [.heic, .jpeg, .tiff, .image]
  static let modelTypes = ["mlpackage", "mlmodelc"].compactMap { UTType(filenameExtension: $0, conformingTo: .package) }
  static let modelGuide = URL(string: "https://developer.apple.com/machine-learning/models/")!
}

struct CameraRawLensDepthPreview: View {
  let lens: CameraRawLensBlurSettings
  let layout: RawGeometryLayout
  let visualizeDepth: Bool
  let pickingFocus: Bool
  let focus: (CGRect) -> Void
  @State private var selection: CGRect?

  var body: some View {
    GeometryReader { space in
      if visualizeDepth {
        Canvas { context, size in
          let columns = 80, rows = 60
          let width = size.width / Double(columns), height = size.height / Double(rows)
          context.withCGContext { graphics in
            graphics.setAllowsAntialiasing(false)
            graphics.setShouldAntialias(false)
            for y in 0..<rows {
              for x in 0..<columns {
                let point = PathPoint((Double(x) + 0.5) / Double(columns), (Double(y) + 0.5) / Double(rows))
                guard let source = try? layout.source(point), let depth = lens.depth.depth(at: source) else { continue }
                if depth < lens.nearFocus {
                  graphics.setFillColor(red: 0.97, green: 0.52, blue: 0.19, alpha: 0.5 + Double(1 - depth) * 0.25)
                } else if depth > lens.farFocus {
                  graphics.setFillColor(red: 0.16, green: 0.42, blue: 0.94, alpha: 0.5 + Double(depth) * 0.25)
                } else {
                  graphics.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.8)
                }
                graphics.fill(CGRect(x: Double(x) * width, y: Double(y) * height, width: width, height: height))
              }
            }
          }
        }
        .allowsHitTesting(false)
        .accessibilityLabel("Depth overlay. White areas are within the focus range.")
      }
      if let selection {
        Rectangle().fill(.white.opacity(0.12))
          .overlay { Rectangle().strokeBorder(.white, lineWidth: 1) }
          .frame(width: selection.width, height: selection.height)
          .position(x: selection.midX, y: selection.midY)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
      if pickingFocus {
        Color.clear.contentShape(Rectangle())
          .toolCursor { _ in .crosshair }
          .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            selection = area(from: value.startLocation, to: value.location, in: space.size)
          }.onEnded { value in
            selection = nil
            guard space.size.width > 0, space.size.height > 0 else { return }
            let rect = area(from: value.startLocation, to: value.location, in: space.size)
            let point = max(rect.width, rect.height) < 5
            focus(CGRect(x: (point ? rect.midX : rect.minX) / space.size.width,
              y: (point ? rect.midY : rect.minY) / space.size.height,
              width: point ? 0 : rect.width / space.size.width,
              height: point ? 0 : rect.height / space.size.height))
          })
          .accessibilityHidden(true)
      }
    }
    .clipped()
  }

  private func area(from start: CGPoint, to end: CGPoint, in size: CGSize) -> CGRect {
    let left = max(0, min(size.width, min(start.x, end.x)))
    let top = max(0, min(size.height, min(start.y, end.y)))
    let right = max(0, min(size.width, max(start.x, end.x)))
    let bottom = max(0, min(size.height, max(start.y, end.y)))
    return CGRect(x: left, y: top, width: right - left, height: bottom - top)
  }
}


struct CameraRawLensBrushGuide: View {
  let stroke: RawBrushMask.Stroke
  let layout: RawGeometryLayout
  let mode: CameraRawLensRefinement.Mode

  var body: some View {
    Canvas { context, size in
      let points = stroke.dabs.compactMap { try? layout.output($0.point) }
        .map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
      guard let start = points.first else { return }
      let color: Color = mode == .focus ? .white : .blue
      let diameter = stroke.radius * 2 * size.width
      if points.count == 1 {
        let circle = CGRect(x: start.x - diameter / 2, y: start.y - diameter / 2,
          width: diameter, height: diameter)
        context.fill(Path(ellipseIn: circle), with: .color(color.opacity(0.24)))
      } else {
        var path = Path()
        path.addLines(points)
        context.stroke(path, with: .color(color.opacity(0.24)),
          style: StrokeStyle(lineWidth: diameter, lineCap: .round, lineJoin: .round))
      }
    }
    .clipped()
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
