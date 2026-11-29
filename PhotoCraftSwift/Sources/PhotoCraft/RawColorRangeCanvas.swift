import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawColorRangeCanvas: View {
  enum Change {
    case replace(RawColorRange.Sample)
    case add(RawColorRange.Sample)
    case remove(Int)
  }

  let layout: RawGeometryLayout
  let samples: [RawColorRange.Sample]
  let change: (Change) -> Void
  let cancel: () -> Void

  @State private var rectangle: CGRect?
  @State private var dragMode: ToolCursor.RawColorSampleMode?

  var body: some View {
    GeometryReader { proxy in
      Rectangle().fill(.clear).contentShape(Rectangle())
        .overlay(alignment: .topLeading) {
          ForEach(samples.indices, id: \.self) { index in
            if let marker = displayedCenter(samples[index], viewport: proxy.size) {
              Circle().strokeBorder(.white, lineWidth: 2)
                .background(Circle().fill(.black.opacity(0.7)))
                .frame(width: 9, height: 9).position(marker)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
          }
          if let rectangle {
            Rectangle().strokeBorder(.white, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
              .frame(width: rectangle.width, height: rectangle.height)
              .offset(x: rectangle.minX, y: rectangle.minY)
              .allowsHitTesting(false).accessibilityHidden(true)
          }
        }
        .gesture(DragGesture(minimumDistance: 0)
          .onChanged { event in
            if dragMode == nil {
              dragMode = .init(NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags, sampleCount: samples.count)
            }
            if dragMode == .replace || dragMode == .add {
              rectangle = Self.area(from: event.startLocation, to: event.location)
            }
          }
          .onEnded { event in
            let mode = dragMode ?? .init(NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags, sampleCount: samples.count)
            rectangle = nil
            dragMode = nil
            finish(mode, from: event.startLocation, to: event.location, viewport: proxy.size)
          })
        .toolCursor { (dragMode ?? .init($0, sampleCount: samples.count)).cursor }
        .accessibilityLabel("Sample colors from the RAW preview")
        .accessibilityHint("Click or drag to sample. Hold Shift to add, or Option to remove a marked sample.")
        .onExitCommand(perform: cancel)
    }
    .clipped()
  }

  private func finish(_ mode: ToolCursor.RawColorSampleMode, from start: CGPoint, to end: CGPoint, viewport: CGSize) {
    guard viewport.width > 0, viewport.height > 0 else { return }
    switch mode {
    case .unavailable: return
    case .remove:
      let nearest = samples.indices.compactMap { index -> (Int, CGFloat)? in
        guard let center = displayedCenter(samples[index], viewport: viewport) else { return nil }
        return (index, hypot(center.x - end.x, center.y - end.y))
      }.min { $0.1 < $1.1 }
      if let (index, distance) = nearest, distance <= 12 { change(.remove(index)) }
    case .replace, .add:
      let box = Self.area(from: start, to: end)
      let center = CGPoint(x: box.midX, y: box.midY)
      let area = box.width >= 4 && box.height >= 4
      let locations = area ? [center, CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
        CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.maxY)] : [center]
      let points = locations.compactMap { location in
        let output = PathPoint(min(1, max(0, location.x / viewport.width)), min(1, max(0, location.y / viewport.height)))
        return try? layout.source(output)
      }
      guard points.count == locations.count, let sample = try? RawColorRange.Sample(points: points) else { return }
      change(mode == .replace ? .replace(sample) : .add(sample))
    }
  }

  private func displayedCenter(_ sample: RawColorRange.Sample, viewport: CGSize) -> CGPoint? {
    guard let point = sample.points.first, let output = try? layout.output(point),
      (0...1).contains(output.x), (0...1).contains(output.y) else { return nil }
    return CGPoint(x: output.x * viewport.width, y: output.y * viewport.height)
  }

  private static func area(from start: CGPoint, to end: CGPoint) -> CGRect {
    CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
  }
}
