import Foundation
import PhotoCraftCore

/// Holds one analysis of the oriented sensor preview. Building another mask from these features
/// does not run model inference again.
package struct RawLandscapeAnalysis: Sendable {
  private let image: Surface
  private let presentation: RawOrientation
  private let labels: RawLandscapeLabels
  private let sky: SelectionMask?
  package let features: Set<RawLandscapeFeature>

  static func analyze(_ image: Surface, presentation: RawOrientation, labels supplied: RawLandscapeLabels? = nil) async throws -> Self {
    let labels: RawLandscapeLabels
    if let supplied { labels = supplied }
    else { labels = try await RawLandscapeDetector.shared.analyze(image) }
    var features = labels.features
    var sky: SelectionMask?
    if features.contains(.sky) {
      sky = try await RawSkyMaskDetector.shared.maskIfDetected(in: image)
      if sky == nil { features.remove(.sky) }
    }
    try Task.checkCancellation()
    return Self(image: image, presentation: presentation, labels: labels, sky: sky, features: features)
  }

  package func coverage(for groups: [[RawLandscapeFeature]]) async throws -> [RawAutomaticMask] {
    let worker = Task.detached(priority: .userInitiated) {
      try groups.map { try mask(for: $0) }
    }
    return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
  }

  package func preview(for selected: Set<RawLandscapeFeature>) throws -> RawLocalMask? {
    guard !selected.isEmpty, selected.isSubset(of: features) else { return nil }
    let chosen = RawLandscapeFeature.ordered(selected)
    let side = max(2, max(labels.width, labels.height))
    let bytes = labels.samples(for: selected.subtracting([.sky]), side: side).map { UInt8($0 * 255) }
    let coverage = try SelectionMask(width: side, height: side, bytes: bytes)
    let origin = PathPoint(0, 0), end = PathPoint(1, 1)
    var parts = [RawMaskComponent]()
    if coverage.bounds != nil {
      let automatic = try RawAutomaticMask(region: .landscape, coverage: coverage,
        orientation: presentation.inverse, landscapeFeatures: chosen)
      parts.append(RawMaskComponent(name: "Landscape", full: origin, zero: end, automatic: automatic))
    }
    if selected.contains(.sky), let sky {
      let automatic = try RawAutomaticMask(region: .sky, coverage: sky, orientation: presentation.inverse)
      parts.append(RawMaskComponent(name: "Sky", full: origin, zero: end, automatic: automatic))
    }
    guard let first = parts.first else { return nil }
    return RawLocalMask(name: "Landscape", gradientName: first.name, full: origin, zero: end,
      additionalComponents: Array(parts.dropFirst()), automatic: first.automatic)
  }

  private func mask(for requested: [RawLandscapeFeature]) throws -> RawAutomaticMask {
    try Task.checkCancellation()
    let chosen = Set(requested)
    guard !chosen.isEmpty, chosen.isSubset(of: features) else {
      throw CraftError.invalid("One or more selected Landscape features were not detected in this photo.")
    }
    let orientation = presentation.inverse
    if requested == [.sky], let sky {
      return try RawAutomaticMask(region: .sky, coverage: sky, orientation: orientation)
    }
    let side = max(labels.width, labels.height)
    let fittedSide = max(2, side)
    let probability = labels.samples(for: chosen.subtracting([.sky]), side: fittedSide)
    guard var coverage = try SkySelection.refineModelMask(image, side: fittedSide, probabilities: probability) else {
      throw CraftError.invalid("No matching Landscape region was found.")
    }
    if chosen.contains(.sky), let sky { coverage = try coverage.combined(with: sky, mode: .add) }
    return try RawAutomaticMask(region: .landscape, coverage: coverage, orientation: orientation,
      landscapeFeatures: requested)
  }
}
