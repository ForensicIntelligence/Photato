import Foundation

public enum RawPeopleFeature: String, CaseIterable, Codable, Identifiable, Sendable {
  case entirePerson, facialSkin, bodySkin, eyebrows, eyeSclera, irisAndPupil, lips, teeth, hair, clothes

  package var requiresVisibleFace: Bool {
    switch self {
    case .entirePerson, .bodySkin, .hair, .clothes: false
    default: true
    }
  }

  public var id: Self { self }
  public var title: String {
    switch self {
    case .entirePerson: "Entire Person"
    case .facialSkin: "Facial Skin"
    case .bodySkin: "Body Skin"
    case .eyeSclera: "Eye Sclera"
    case .irisAndPupil: "Iris and Pupil"
    default: rawValue.capitalized
    }
  }
}

public struct RawPeopleMaskRecipe: Codable, Equatable, Hashable, Sendable {
  /// Display order in the oriented source image. A missing index selects all people.
  public let personIndex: Int?
  public let features: [RawPeopleFeature]
  public let synchronizeAll: Bool?
  /// The detected recipient selection when it differs from the original request.
  public let matchedPersonIndex: Int?

  public init(personIndex: Int? = nil, features: Set<RawPeopleFeature>, synchronizeAll: Bool = false,
    matchedPersonIndex: Int? = nil) throws {
    self.personIndex = personIndex
    self.features = RawPeopleFeature.allCases.filter(features.contains)
    self.synchronizeAll = synchronizeAll ? true : nil
    self.matchedPersonIndex = matchedPersonIndex
    try validate()
  }

  package var title: String {
    let person = (matchedPersonIndex ?? personIndex).map { "Person \($0)" } ?? "All People"
    return "\(person) · \(features.map(\.title).joined(separator: ", "))"
  }

  package var groupTitle: String {
    let person = (matchedPersonIndex ?? personIndex).map { "Person \($0)" } ?? "All People"
    return "\(person) - \(features.map(\.title).joined(separator: ", "))"
  }

  package func recipientRecipe(matching match: Int?) throws -> Self {
    guard synchronizeAll != true, let personIndex else { return try Self(features: Set(features)) }
    return try Self(personIndex: personIndex, features: Set(features), matchedPersonIndex: match == personIndex ? nil : match)
  }

  package func validate() throws {
    guard (synchronizeAll == nil || synchronizeAll == true && personIndex != nil),
          (matchedPersonIndex == nil || (matchedPersonIndex ?? 0) > 0 && personIndex != nil
            && matchedPersonIndex != personIndex && synchronizeAll == nil),
          personIndex.map({ $0 > 0 }) != false, !features.isEmpty,
          features == RawPeopleFeature.allCases.filter(Set(features).contains),
          !features.contains(.entirePerson) || features.count == 1 else {
      throw CraftError.invalid("Choose a detected person and distinct features, or Entire Person.")
    }
  }
}

/// A single confirmation creates all selected components within one undo transaction.
package struct RawPeopleMaskEdit: Sendable {
  package let recipe: RawPeopleMaskRecipe
  package let separateMasks: Bool
  package let target: UUID?
  package let operation: RawMaskOperation

  package init(recipe: RawPeopleMaskRecipe, separateMasks: Bool = false, target: UUID? = nil,
    operation: RawMaskOperation = .add) {
    self.recipe = recipe
    self.separateMasks = separateMasks
    self.target = target
    self.operation = operation
  }

  package func componentRecipes() throws -> [RawPeopleMaskRecipe] {
    if target != nil, operation == .intersect { return [recipe] }
    return try recipe.features.map { try RawPeopleMaskRecipe(personIndex: recipe.personIndex, features: [$0],
      synchronizeAll: recipe.synchronizeAll == true) }
  }

  package func adaptingToSinglePerson() throws -> Self {
    guard let personIndex = recipe.personIndex else { return self }
    let adaptive = try RawPeopleMaskRecipe(personIndex: personIndex, features: Set(recipe.features), synchronizeAll: true)
    return Self(recipe: adaptive, separateMasks: separateMasks, target: target, operation: operation)
  }

  package func validate(in settings: RawDevelopment) throws {
    try recipe.validate()
    let edit = RawAutomaticMaskEdit(region: .people, target: target, operation: operation, peopleRecipe: recipe)
    try edit.validate(in: settings)
    let count = settings.localMasks?.count ?? 0
    guard target != nil || !separateMasks || recipe.features.count <= RawLocalMask.maximumCount - count else {
      throw CraftError.invalid("Remove masks or create one combined People mask.")
    }
  }

  package func applying(_ coverages: [RawAutomaticMask], to settings: RawDevelopment)
    throws -> (settings: RawDevelopment, group: UUID, component: UUID) {
    try validate(in: settings)
    let recipes = try componentRecipes()
    guard coverages.count == recipes.count else { throw CraftError.invalid("The People selection is incomplete.") }
    var draft = settings
    var destination = target
    var first: (group: UUID, component: UUID)?
    for (coverage, component) in zip(coverages, recipes) {
      let edit = RawAutomaticMaskEdit(region: .people, target: destination, operation: operation, peopleRecipe: component)
      let result = try edit.applying(coverage, to: draft)
      draft = result.settings
      if destination == nil, separateMasks || recipes.count == 1, component.features != [.entirePerson],
         let index = draft.localMasks?.firstIndex(where: { $0.id == result.group }) {
        draft.localMasks?[index].name = component.groupTitle
      }
      if first == nil { first = (result.group, result.component) }
      if !separateMasks && target == nil { destination = result.group }
    }
    guard let first else { throw CraftError.invalid("The People mask has no coverage.") }
    return (draft, first.group, first.component)
  }
}
