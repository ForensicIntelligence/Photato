import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawLuminanceSampleCanvas: View {
  let layout: RawGeometryLayout
  let plane: CameraRawScalarPlane
  let commit: (RawLuminanceRange) -> Void
  let cancel: () -> Void
  @State private var selection: CGRect?

  var body: some View {
    GeometryReader { proxy in
      Rectangle().fill(.clear).contentShape(Rectangle())
        .overlay(alignment: .topLeading) {
          if let selection {
            Rectangle().strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
              .frame(width: selection.width, height: selection.height)
              .offset(x: selection.minX, y: selection.minY)
              .allowsHitTesting(false)
          }
        }
        .gesture(DragGesture(minimumDistance: 0)
          .onChanged { drag in
            selection = rectangle(from: drag.startLocation, to: drag.location)
          }
          .onEnded { drag in
            selection = nil
            let box = rectangle(from: drag.startLocation, to: drag.location)
            if let sample = sample(in: box, viewport: proxy.size) { commit(sample) }
          })
        .toolCursor { _ in .symbol("eyedropper", nil) }
        .accessibilityLabel("Sample brightness from the RAW preview")
        .onExitCommand(perform: cancel)
    }
    .clipped()
  }

  private func rectangle(from start: CGPoint, to end: CGPoint) -> CGRect {
    CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
  }

  private func sample(in box: CGRect, viewport: CGSize) -> RawLuminanceRange? {
    guard viewport.width > 0, viewport.height > 0 else { return nil }
    func sensorPoint(_ x: CGFloat, _ y: CGFloat) -> PathPoint? {
      let point = PathPoint(min(1, max(0, x / viewport.width)), min(1, max(0, y / viewport.height)))
      return try? layout.source(point)
    }
    let marker = sensorPoint(box.midX, box.midY)
    let area = box.width >= 4 && box.height >= 4
    let divisions = area ? 16 : 1
    var brightness: [Float] = []
    for y in 0..<divisions {
      for x in 0..<divisions {
        let column = box.minX + (CGFloat(x) + 0.5) / CGFloat(divisions) * box.width
        let row = box.minY + (CGFloat(y) + 0.5) / CGFloat(divisions) * box.height
        if let point = sensorPoint(column, row), let value = plane.sample(at: point) {
          brightness.append(value)
        }
      }
    }
    guard let low = brightness.min(), let high = brightness.max() else { return nil }
    let padding: Float = area ? 0.02 : 0.04
    let lower = max(0, low - padding)
    let upper = min(1, high + padding)
    let corners = area ? [sensorPoint(box.minX, box.minY), sensorPoint(box.maxX, box.minY),
      sensorPoint(box.minX, box.maxY), sensorPoint(box.maxX, box.maxY)] : []
    let positions = ([marker] + corners).compactMap { point -> PathPoint? in
      guard let point, (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
      return point
    }
    return try? RawLuminanceRange(lowerFeather: max(0, lower - 0.08), lowerFull: lower, upperFull: upper,
      upperFeather: min(1, upper + 0.08), samplePoints: positions.count == corners.count + 1 ? positions : nil)
  }
}
