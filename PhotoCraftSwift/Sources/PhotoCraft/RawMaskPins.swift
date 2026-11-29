import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

struct RawMaskPin: Identifiable {
  struct ID: Hashable {
    let mask: UUID
    let component: UUID
  }

  enum Kind: String, CaseIterable {
    case linearGradient, radialGradient, brush, colorRange, luminanceRange

    var usesGradientHandle: Bool { self == .linearGradient || self == .radialGradient }

    var symbol: String {
      switch self {
      case .linearGradient: "rectangle.split.2x1"
      case .radialGradient: "circle.circle"
      case .brush: "paintbrush.pointed"
      case .colorRange: "eyedropper"
      case .luminanceRange: "circle.lefthalf.filled"
      }
    }
  }

  let id: ID
  let maskName: String
  let componentName: String
  let kind: Kind
  let position: PathPoint
  let enabled: Bool

  static func projected(in masks: [RawLocalMask], layout: RawGeometryLayout) -> [Self] {
    masks.flatMap { mask in
      mask.orderedComponents.compactMap { component in
        guard let (kind, position) = anchor(of: component, layout: layout),
          (0...1).contains(position.x), (0...1).contains(position.y) else { return nil }
        return Self(id: ID(mask: mask.id, component: component.id), maskName: mask.name,
          componentName: component.name, kind: kind, position: position, enabled: mask.enabled && component.enabled)
      }
    }
  }

  static func visible(in masks: [RawLocalMask], layout: RawGeometryLayout, selectedMask: UUID?,
    selectedComponent: UUID?, includeUnselected: Bool) -> [Self] {
    let candidates = includeUnselected ? masks : masks.filter { $0.id == selectedMask }
    let selected = selectedMask.flatMap { mask in selectedComponent.map { ID(mask: mask, component: $0) } }
    return projected(in: candidates, layout: layout).filter { $0.id != selected || !$0.kind.usesGradientHandle }
  }

  private static func anchor(of component: RawMaskComponent, layout: RawGeometryLayout) -> (Kind, PathPoint)? {
    guard component.automatic == nil else { return nil }
    if let brush = component.brush {
      return project(brush.strokes.first(where: { $0.centerWeight > 0 })?.dabs.first?.point, as: .brush, layout: layout)
    }
    if let color = component.colorRange {
      return project(color.samples.first?.points.first, as: .colorRange, layout: layout)
    }
    if let luminance = component.luminance {
      return project(luminance.samplePoints?.first, as: .luminanceRange, layout: layout)
    }
    if let radial = component.radial {
      let sensor = CGSize(width: layout.width, height: layout.height)
      return project(radial.geometry(full: component.full, zero: component.zero, in: sensor)?.center,
        as: .radialGradient, layout: layout)
    }
    guard let first = try? layout.output(component.full), let last = try? layout.output(component.zero) else { return nil }
    return (.linearGradient, PathPoint((first.x + last.x) / 2, (first.y + last.y) / 2))
  }

  private static func project(_ source: PathPoint?, as kind: Kind, layout: RawGeometryLayout) -> (Kind, PathPoint)? {
    guard let source, let position = try? layout.output(source) else { return nil }
    return (kind, position)
  }
}

struct RawMaskPins: View {
  let pins: [RawMaskPin]
  let selected: RawMaskPin.ID?
  let select: (RawMaskPin.ID) -> Void

  var body: some View {
    GeometryReader { geometry in
      ForEach(pins) { pin in
        let active = pin.id == selected
        Button { select(pin.id) } label: {
          Image(systemName: pin.kind.symbol)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 16, height: 16)
            .background(active ? Color.accentColor : Color.black.opacity(0.76), in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1) }
            .opacity(pin.enabled ? 1 : 0.65)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .toolCursor { _ in .arrow }
        .accessibilityLabel("Select \(pin.componentName) in \(pin.maskName)")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("\(pin.maskName) — \(pin.componentName)")
        .position(x: pin.position.x * geometry.size.width, y: pin.position.y * geometry.size.height)
      }
    }
    .clipped()
  }
}
