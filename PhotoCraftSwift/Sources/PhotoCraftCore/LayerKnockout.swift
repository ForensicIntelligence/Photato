/// The boundary through which a layer reveals earlier artwork.
public enum LayerKnockout: String, Codable, CaseIterable, Sendable {
  case shallow, deep

  public static let archiveVersion = 128
  public static let actionsVersion = 84

  package static func blendModes(depth: PixelDepth) -> [BlendMode] {
    switch depth {
    case .u8:
      [.normal, .darken, .multiply, .colorBurn, .linearBurn, .darkerColor,
        .lighten, .screen, .colorDodge, .linearDodge, .lighterColor, .overlay, .hardLight, .difference, .exclusion, .subtract, .divide]
    case .u16:
      [.normal, .darken, .multiply, .colorBurn, .linearBurn, .darkerColor,
        .lighten, .screen, .colorDodge, .linearDodge, .lighterColor, .overlay, .hardLight, .vividLight, .linearLight, .pinLight, .difference, .subtract, .divide]
    case .f32:
      [.normal, .darken, .multiply, .darkerColor, .lighten, .linearDodge, .lighterColor, .difference, .subtract]
    }
  }

  package var psdValue: UInt8 { self == .shallow ? 1 : 2 }

  package init?(psdValue: UInt8) {
    switch psdValue {
    case 1: self = .shallow
    case 2: self = .deep
    default: return nil
    }
  }
}

extension CraftDocument {
  package var requiresKnockoutArchive: Bool {
    func hasKnockout(_ layer: Layer) -> Bool {
      layer.style?.knockout != nil || layer.videoKeyframes?.contains(where: { $0.style?.knockout != nil }) == true
    }
    func capturedKnockout(_ states: [LayerCompLayerState]) -> Bool {
      states.contains(where: { $0.appearance?.style?.knockout != nil })
    }
    if layers.contains(where: hasKnockout)
      || animation?.frames.contains(where: { $0.layers.contains(where: { $0.style?.knockout != nil }) }) == true
      || layerComps?.comps.contains(where: { capturedKnockout($0.layers) }) == true
      || layerComps?.lastDocumentState.map(capturedKnockout) == true { return true }
    var retained = videoTimeline?.retainedFrameSources ?? []
    if let source = animation?.retainedVideoSource { retained.append(source) }
    while let source = retained.popLast() {
      if source.layers.contains(where: hasKnockout) { return true }
      retained.append(contentsOf: source.timeline.retainedFrameSources ?? [])
    }
    return false
  }
}
