import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawObjectMaskRectangleCanvas: View {
  let layout: RawGeometryLayout
  let commit: (RawObjectMaskGuide) -> Void
  let cancel: () -> Void

  @State private var rectangle: CGRect?

  var body: some View {
    GeometryReader { geometry in
      Rectangle().fill(.clear).contentShape(Rectangle())
        .overlay(alignment: .topLeading) {
          if let rectangle {
            Rectangle().strokeBorder(.white, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
              .frame(width: rectangle.width, height: rectangle.height)
              .offset(x: rectangle.minX, y: rectangle.minY)
              .allowsHitTesting(false).accessibilityHidden(true)
          }
        }
        .gesture(DragGesture(minimumDistance: 2)
          .onChanged { rectangle = Self.frame($0.startLocation, $0.location) }
          .onEnded {
            rectangle = nil
            draw(Self.frame($0.startLocation, $0.location), in: geometry.size)
          })
        .toolCursor { _ in .crosshair }
        .accessibilityLabel("Draw an object rectangle on the Camera Raw preview")
        .accessibilityHint("Drag around one or more objects. Press Escape to cancel.")
        .onExitCommand(perform: cancel)
    }
    .clipped()
  }

  private static func frame(_ start: CGPoint, _ end: CGPoint) -> CGRect {
    CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
      width: abs(start.x - end.x), height: abs(start.y - end.y))
  }

  private func draw(_ rect: CGRect, in viewport: CGSize) {
    guard viewport.width > 0, viewport.height > 0 else { return }
    let box = rect.intersection(CGRect(origin: .zero, size: viewport))
    guard box.width >= 3, box.height >= 3 else { return }
    let corners = [(box.minX, box.minY), (box.maxX, box.minY), (box.maxX, box.maxY), (box.minX, box.maxY)]
    do {
      let points = try corners.map { try layout.source(PathPoint($0 / viewport.width, $1 / viewport.height)) }
      commit(try RawObjectMaskGuide(kind: .rectangle, points: points))
    } catch {
      // A perspective horizon can make a corner unmappable. Leave the guide armed.
      return
    }
  }
}

struct RawObjectBrushGuideOverlay: View {
  let layout: RawGeometryLayout
  let stroke: RawBrushMask.Stroke

  var body: some View {
    Canvas { context, size in
      let centers = stroke.dabs.compactMap { dab in
        (try? layout.output(dab.point)).map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
      }
      guard let first = centers.first, let center = stroke.dabs.first?.point,
        let tip = try? layout.output(PathPoint(center.x + stroke.radius, center.y)) else { return }
      let radius = max(1, hypot(tip.x * size.width - first.x, tip.y * size.height - first.y))
      let shape = Path { path in
        path.move(to: first)
        for point in centers.dropFirst() { path.addLine(to: point) }
      }
      let guide = GraphicsContext.Shading.color(.red.opacity(0.56))
      if centers.count == 1 {
        context.fill(Path(ellipseIn: CGRect(x: first.x - radius, y: first.y - radius,
          width: radius * 2, height: radius * 2)), with: guide)
      } else {
        context.stroke(shape, with: guide, style: StrokeStyle(lineWidth: radius * 2, lineCap: .round, lineJoin: .round))
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
