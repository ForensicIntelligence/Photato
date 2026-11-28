import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawUprightGuideOverlay: View {
  let layout: RawGeometryLayout
  let guides: [RawUprightGuide]
  let showGuides: Bool
  let editing: Bool
  let change: ([RawUprightGuide]) -> Void

  private struct Drag {
    let layout: RawGeometryLayout
    let from: PathPoint
    let guideIndex: Int?
    let startHandle: Bool
    var to: PathPoint
  }

  @State private var drag: Drag?

  var body: some View {
    GeometryReader { geometry in
      Canvas { context, size in
        let visible = proposedGuides()
        for guide in visible {
          guard let a = displayPoint(guide.start, layout: layout, size: size),
            let b = displayPoint(guide.end, layout: layout, size: size) else { continue }
          var line = Path()
          line.move(to: a)
          line.addLine(to: b)
          context.stroke(line, with: .color(.black.opacity(0.8)), lineWidth: 3)
          let color: Color = guide.axis == .horizontal ? .cyan : .yellow
          let stroke = StrokeStyle(lineWidth: 1.5, dash: guide.axis == .horizontal ? [] : [5, 3])
          context.stroke(line, with: .color(color), style: stroke)
          for point in [a, b] {
            let handle = Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
            context.fill(handle, with: .color(.black))
            context.stroke(handle, with: .color(color), lineWidth: 1.5)
          }
        }
      }
      .contentShape(Rectangle())
      .toolCursor { _ in .crosshair }
      .gesture(DragGesture(minimumDistance: 2)
        .onChanged { update($0, size: geometry.size) }
        .onEnded { value in
          update(value, size: geometry.size)
          guard drag != nil else { return }
          let adjusted = proposedGuides()
          drag = nil
          if adjusted != guides { change(adjusted) }
        })
    }
    .clipped()
    .allowsHitTesting(editing)
    .accessibilityHidden(true)
    .onChange(of: editing) { _, enabled in if !enabled { drag = nil } }
  }

  private func displayPoint(_ point: PathPoint, layout: RawGeometryLayout, size: CGSize) -> CGPoint? {
    guard let pixel = try? layout.output(point) else { return nil }
    return CGPoint(x: pixel.x * size.width, y: pixel.y * size.height)
  }

  private func sourcePoint(_ location: CGPoint, layout: RawGeometryLayout, size: CGSize) -> PathPoint? {
    guard size.width > 0, size.height > 0 else { return nil }
    return try? layout.source(PathPoint(location.x / size.width, location.y / size.height))
  }

  private func update(_ value: DragGesture.Value, size: CGSize) {
    if drag == nil, let from = sourcePoint(value.startLocation, layout: layout, size: size) {
      let handles = guides.enumerated().flatMap { index, guide in
        [(index, true, guide.start), (index, false, guide.end)]
      }
      let hit = handles.first { _, _, point in
        guard showGuides, let handle = displayPoint(point, layout: layout, size: size) else { return false }
        return hypot(handle.x - value.startLocation.x, handle.y - value.startLocation.y) <= 10
      }
      guard hit != nil || ((0...1).contains(from.x) && (0...1).contains(from.y)) else { return }
      drag = Drag(layout: layout, from: from, guideIndex: hit?.0, startHandle: hit?.1 ?? false, to: from)
    }
    guard let drag, let to = sourcePoint(value.location, layout: drag.layout, size: size) else { return }
    self.drag?.to = PathPoint(max(0, min(1, to.x)), max(0, min(1, to.y)))
  }

  private func proposedGuides() -> [RawUprightGuide] {
    guard let drag else { return showGuides ? guides : [] }
    var result = guides
    if let index = drag.guideIndex, result.indices.contains(index) {
      if drag.startHandle { result[index].start = drag.to }
      else { result[index].end = drag.to }
    } else {
      let dx = abs(drag.to.x - drag.from.x) * Double(drag.layout.width)
      let dy = abs(drag.to.y - drag.from.y) * Double(drag.layout.height)
      guard hypot(drag.to.x - drag.from.x, drag.to.y - drag.from.y) >= 0.005 else { return guides }
      let axis: RawUprightGuide.Axis = dx >= dy ? .horizontal : .vertical
      result.append(.init(axis: axis, start: drag.from, end: drag.to))
    }
    return result
  }
}

struct RawUprightGuideControls: View {
  let guides: [RawUprightGuide]
  let canDraw: Bool
  @Binding var drawing: Bool
  @Binding var showGuides: Bool
  let change: ([RawUprightGuide]) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Toggle("Draw Guides", isOn: $drawing)
        .disabled(!canDraw)
        .help("Drag along a feature that should be horizontal or vertical.")
        .onChange(of: drawing) { _, enabled in if enabled { showGuides = true } }
      HStack {
        Toggle("Show Guides", isOn: $showGuides)
        Spacer()
        Button("Clear Guides") { change([]) }.disabled(guides.isEmpty)
      }
      Menu("Add Guide") {
        ForEach(RawUprightGuide.Axis.allCases, id: \.self) { axis in
          Button(axis.rawValue.capitalized) { add(axis) }
            .disabled(guides.count(where: { $0.axis == axis }) >= 2)
        }
      }
      .disabled(guides.count >= RawGuidedUpright.maximumGuides)
      ForEach(Array(guides.enumerated()), id: \.offset) { index, guide in
        DisclosureGroup("Guide \(index + 1) · \(guide.axis.rawValue.capitalized)") {
          Picker("Direction", selection: Binding(get: { guide.axis }, set: { axis in
            edit(index) { $0.axis = axis }
          })) {
            ForEach(RawUprightGuide.Axis.allCases, id: \.self) { axis in Text(axis.rawValue.capitalized).tag(axis) }
          }
          field("Start X", index, \.start.x)
          field("Start Y", index, \.start.y)
          field("End X", index, \.end.x)
          field("End Y", index, \.end.y)
          Button("Remove Guide \(index + 1)") {
            var updated = guides
            updated.remove(at: index)
            change(updated)
          }
        }
      }
    }
  }

  private func field(_ title: String, _ index: Int, _ key: WritableKeyPath<RawUprightGuide, Double>) -> some View {
    LabeledContent(title) {
      TextField(title, value: Binding(get: { guides[index][keyPath: key] }, set: { value in
        edit(index) { $0[keyPath: key] = value }
      }), format: .percent.precision(.fractionLength(0...2)))
        .labelsHidden().frame(width: 72).textFieldStyle(.roundedBorder)
    }
  }

  private func edit(_ index: Int, _ body: (inout RawUprightGuide) -> Void) {
    var updated = guides
    body(&updated[index])
    change(updated)
  }

  private func add(_ axis: RawUprightGuide.Axis) {
    let position = guides.contains { $0.axis == axis } ? 0.75 : 0.25
    let guide = axis == .horizontal
      ? RawUprightGuide(axis: axis, start: .init(0.2, position), end: .init(0.8, position))
      : RawUprightGuide(axis: axis, start: .init(position, 0.2), end: .init(position, 0.8))
    change(guides + [guide])
  }
}
