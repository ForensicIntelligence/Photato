import CoreGraphics
import Foundation
import PhotoCraftCore

package struct RawPeopleChoice: Identifiable, Sendable {
  /// Zero is the group shortcut. Positive indices select an individual.
  package let id: Int
  package let thumbnail: CGImage?
  package var personIndex: Int? { id == 0 ? nil : id }
  package var title: String { personIndex.map { "Person \($0)" } ?? "All People" }
}

package struct RawPeopleOptions: Sendable {
  package let personIndex: Int?
  fileprivate let previews: [RawPeopleFeature: SelectionMask]
  fileprivate let orientation: RawOrientation
  package var features: [RawPeopleFeature] { RawPeopleFeature.allCases.filter { previews[$0] != nil } }

  package func overlay(features: Set<RawPeopleFeature>) throws -> RawLocalMask? {
    guard !features.isEmpty else { return nil }
    let recipe = try RawPeopleMaskRecipe(personIndex: personIndex, features: features)
    guard features.isSubset(of: Set(self.features)) else { return nil }
    var result: SelectionMask?
    for feature in recipe.features {
      result = try previews[feature]?.combined(with: result, mode: .add)
    }
    guard let result else { return nil }
    let coverage = try RawAutomaticMask(region: .people, coverage: result, orientation: orientation, peopleRecipe: recipe)
    return RawLocalMask(name: recipe.title, full: PathPoint(0, 0), zero: PathPoint(1, 1), automatic: coverage)
  }
}

package struct RawPeopleAnalysis: Sendable {
  private let image: Surface
  private let presentation: RawOrientation
  private let grid: RawPersonInstanceGrid
  private let landmarks: [RawPeopleLandmarks]
  private let parts: PeopleFeatureMap?
  package let choices: [RawPeopleChoice]

  static func analyze(_ image: Surface, presentation: RawOrientation, labels supplied: RawLandscapeLabels? = nil,
    featuresDetector: (any PeopleFeaturesDetecting)? = CoreMLPeopleFeaturesDetector.bundled) async throws -> Self {
    let grid: RawPersonInstanceGrid
    if let supplied { grid = supplied.people }
    else { grid = try await RawLandscapeDetector.shared.analyze(image).people }
    guard !grid.people.isEmpty else {
      return Self(image: image, presentation: presentation, grid: grid, landmarks: [], parts: nil, choices: [])
    }
    async let identifying = RawPeopleLandmarks.detect(in: image, people: grid)
    let parts: PeopleFeatureMap?
    do { parts = try await featuresDetector?.features(in: image) }
    catch is CancellationError { throw CancellationError() }
    catch { parts = nil }
    let landmarks = try await identifying
    try Task.checkCancellation()
    let thumbnailFrame = try RasterPreviewRequest.overview(width: image.width, height: image.height, maximumSide: 512)
    let preview = try RasterIO.displayImage(try thumbnailFrame.reducing(image))
    let pixelBounds = CGRect(x: 0, y: 0, width: preview.width, height: preview.height)
    var choices = [RawPeopleChoice]()
    if grid.people.count > 1 { choices.append(RawPeopleChoice(id: 0, thumbnail: nil)) }
    for person in grid.people {
      let segment = grid.normalizedBounds(of: person)
      let head = landmarks.first { $0.personIndex == person.index }?.bounds
        ?? CGRect(x: segment.minX, y: segment.minY, width: segment.width, height: segment.height * 0.4)
      let scale = CGAffineTransform(scaleX: Double(preview.width), y: Double(preview.height))
      let scaled = head.applying(scale)
      let side = max(scaled.width, scaled.height) * 1.22
      let area = CGRect(x: scaled.midX - side / 2, y: scaled.midY - side / 2, width: side, height: side)
        .integral.intersection(pixelBounds)
      let thumbnail = area.isNull || area.isEmpty ? nil : preview.cropping(to: area)
      choices.append(RawPeopleChoice(id: person.index, thumbnail: thumbnail))
    }
    return Self(image: image, presentation: presentation, grid: grid, landmarks: landmarks, parts: parts, choices: choices)
  }

  package func options(personIndex: Int?) async throws -> RawPeopleOptions {
    let selected = try indices(for: personIndex)
    let worker = Task.detached(priority: .userInitiated) {
      let request = try RasterPreviewRequest.overview(width: image.width, height: image.height, maximumSide: 512)
      let frame = try request.reducing(image)
      let whole = try grid.coverage(indices: selected, in: frame)
      var previews: [RawPeopleFeature: SelectionMask] = [.entirePerson: whole]
      for feature in RawPeopleFeature.allCases where feature != .entirePerson {
        if let detail = try mask(feature, indices: selected, image: frame, whole: whole),
           try detail.denseBytes().contains(where: { $0 >= 128 }) {
          previews[feature] = detail
        }
      }
      return RawPeopleOptions(personIndex: personIndex, previews: previews, orientation: presentation.inverse)
    }
    return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
  }

  package func apply(_ edit: RawPeopleMaskEdit, to settings: RawDevelopment) async throws
    -> (settings: RawDevelopment, group: UUID, component: UUID) {
    let resolved = grid.people.count == 1 ? try edit.adaptingToSinglePerson() : edit
    try resolved.validate(in: settings)
    let masks = try await coverage(for: resolved.componentRecipes())
    return try resolved.applying(masks, to: settings)
  }

  func synchronizedCoverage(for recipes: [RawPeopleMaskRecipe]) async throws -> [RawAutomaticMask] {
    let leadingFace = landmarks.min { $0.bounds.midX < $1.bounds.midX }?.personIndex
    let selected = try recipes.map { recipe in
      let canUseSilhouette = recipe.features.contains { !$0.requiresVisibleFace }
      return try recipe.recipientRecipe(matching: leadingFace ?? (canUseSilhouette ? grid.people.first?.index : nil))
    }
    return try await coverage(for: selected, preservingUnavailable: true)
  }

  private func unavailableMask(for recipe: RawPeopleMaskRecipe) throws -> RawAutomaticMask {
    try RawAutomaticMask(region: .people, coverage: SelectionMask.empty(width: 1, height: 1),
      orientation: presentation.inverse, peopleRecipe: recipe, unavailableCoverage: true)
  }

  package func coverage(for recipes: [RawPeopleMaskRecipe], preservingUnavailable: Bool = false) async throws -> [RawAutomaticMask] {
    let worker = Task.detached(priority: .userInitiated) {
      var individuals: [Set<Int>: SelectionMask] = [:]
      return try recipes.map { recipe in
        try recipe.validate()
        let personIndex = recipe.matchedPersonIndex ?? recipe.personIndex
        if preservingUnavailable,
           grid.people.isEmpty || (personIndex != nil && !grid.people.contains(where: { $0.index == personIndex })) {
          return try unavailableMask(for: recipe)
        }
        let hasSelectedFace = personIndex == nil || landmarks.contains { $0.personIndex == personIndex }
        let selected = try indices(for: recipe.matchedPersonIndex ?? recipe.personIndex)
        let whole: SelectionMask
        if let prior = individuals[selected] { whole = prior }
        else {
          whole = try grid.coverage(indices: selected, in: image)
          individuals[selected] = whole
        }
        var result: SelectionMask?
        for feature in recipe.features {
          if preservingUnavailable, feature.requiresVisibleFace, !hasSelectedFace { continue }
          guard let featureMask = try mask(feature, indices: selected, image: image, whole: whole), featureMask.bounds != nil else {
            if preservingUnavailable { continue }
            throw CraftError.invalid("\(feature.title) was not detected for the selected people.")
          }
          result = try featureMask.combined(with: result, mode: .add)
        }
        guard let result else {
          if preservingUnavailable { return try unavailableMask(for: recipe) }
          throw CraftError.invalid("No People mask was found.")
        }
        return try RawAutomaticMask(region: .people, coverage: result, orientation: presentation.inverse, peopleRecipe: recipe)
      }
    }
    return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
  }

  private func indices(for personIndex: Int?) throws -> Set<Int> {
    if let personIndex, grid.people.contains(where: { $0.index == personIndex }) { return [personIndex] }
    guard personIndex == nil, !grid.people.isEmpty else {
      throw CraftError.invalid("The selected person was not detected in this photo.")
    }
    return Set(grid.people.map(\.index))
  }

  private func mask(_ feature: RawPeopleFeature, indices: Set<Int>, image: Surface,
    whole: SelectionMask) throws -> SelectionMask? {
    try Task.checkCancellation()
    switch feature {
    case .entirePerson: return whole
    case .bodySkin: return try parts?.restricting(whole, to: [.bodySkin])
    case .facialSkin: return try parts?.restricting(whole, to: [.faceSkin])
    case .hair: return try parts?.restricting(whole, to: [.hair])
    case .clothes: return try parts?.restricting(whole, to: [.clothes])
    case .eyebrows, .eyeSclera, .irisAndPupil, .lips, .teeth:
      guard let detail = RawPortraitDetail(rawValue: feature.rawValue) else { return nil }
      var result: SelectionMask?
      for face in landmarks where indices.contains(face.personIndex) {
        if let coverage = try detail.coverage(face, in: image, person: whole) {
          result = try coverage.combined(with: result, mode: .add)
        }
      }
      return result
    }
  }
}
