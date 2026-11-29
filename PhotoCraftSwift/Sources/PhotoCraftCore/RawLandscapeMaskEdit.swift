import Foundation

public enum RawLandscapeFeature: String, CaseIterable, Codable, Identifiable, Sendable {
  case sky, snow, architecture, vegetation, water, naturalGround, artificialGround, mountains

  public var id: Self { self }
  public var title: String {
    switch self {
    case .naturalGround: "Natural Ground"
    case .artificialGround: "Artificial Ground"
    default: rawValue.capitalized
    }
  }

  package static func ordered(_ features: Set<Self>) -> [Self] { allCases.filter(features.contains) }
}

/// One Landscape confirmation is one history operation, even when it creates multiple mask groups.
package struct RawLandscapeMaskEdit: Sendable {
  package let features: Set<RawLandscapeFeature>
  package let separateMasks: Bool
  package let target: UUID?
  package let operation: RawMaskOperation

  package init(features: Set<RawLandscapeFeature>, separateMasks: Bool = true, target: UUID? = nil,
    operation: RawMaskOperation = .add) {
    self.features = features
    self.separateMasks = separateMasks
    self.target = target
    self.operation = operation
  }

  package var componentFeatures: [[RawLandscapeFeature]] {
    let chosen = RawLandscapeFeature.ordered(features)
    return target != nil && operation == .intersect ? [chosen] : chosen.map { [$0] }
  }

  package func validate(in settings: RawDevelopment) throws {
    guard !features.isEmpty else { throw CraftError.invalid("Choose at least one detected landscape feature.") }
    let groups = settings.localMasks ?? []
    if let target {
      guard groups.contains(where: { $0.id == target }) else {
        throw CraftError.invalid("The Camera Raw mask is no longer available.")
      }
    } else {
      guard operation == .add else { throw CraftError.invalid("Choose a mask to refine.") }
      let count = separateMasks ? features.count : 1
      guard count <= RawLocalMask.maximumCount - groups.count else {
        throw CraftError.invalid("Remove masks or create one combined Landscape mask.")
      }
    }
  }

  package func applying(_ coverages: [RawAutomaticMask], to settings: RawDevelopment)
    throws -> (settings: RawDevelopment, group: UUID, component: UUID) {
    try validate(in: settings)
    let expected = componentFeatures
    guard coverages.count == expected.count,
          zip(coverages, expected).allSatisfy({ coverage, features in
            features == [.sky] ? coverage.region == .sky : coverage.landscapeFeatures == features
          })
    else { throw CraftError.invalid("The detected landscape features do not match the requested mask.") }
    var draft = settings
    var destination = target
    var first: (group: UUID, component: UUID)?
    for (index, coverage) in coverages.enumerated() {
      let request = RawAutomaticMaskEdit(region: coverage.region, target: destination, operation: operation,
        landscapeFeatures: coverage.landscapeFeatures)
      let created = try request.applying(coverage, to: draft)
      draft = created.settings
      if let groupIndex = draft.localMasks?.firstIndex(where: { $0.id == created.group }),
         var group = draft.localMasks?[groupIndex] {
        if destination == nil && (separateMasks || features.count == 1) {
          group.name = expected[index][0].title
        }
        let componentName = expected[index].map(\.title).joined(separator: ", ")
        if group.primaryComponent.id == created.component {
          var primary = group.primaryComponent
          primary.name = componentName
          group.primaryComponent = primary
        } else if let componentIndex = group.additionalComponents?.firstIndex(where: { $0.id == created.component }) {
          group.additionalComponents?[componentIndex].name = componentName
        }
        draft.localMasks?[groupIndex] = group
      }
      if first == nil { first = (created.group, created.component) }
      if !separateMasks && target == nil { destination = created.group }
    }
    guard let first else { throw CraftError.invalid("The Landscape mask has no coverage.") }
    try draft.validate()
    return (draft, first.group, first.component)
  }
}
