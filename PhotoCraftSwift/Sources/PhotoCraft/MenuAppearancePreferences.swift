import AppKit
import Observation
import PhotoCraftCore

enum MenuItemColor: String, CaseIterable, Codable, Sendable {
  case red, orange, yellow, green, seafoam, blue, indigo, magenta, fuchsia, violet, gray

  var title: String { rawValue.capitalized }

  var color: NSColor {
    switch self {
    case .red: .systemRed
    case .orange: .systemOrange
    case .yellow: .systemYellow
    case .green: .systemGreen
    case .seafoam: .systemMint
    case .blue: .systemBlue
    case .indigo: .systemIndigo
    case .magenta: .systemPink
    case .fuchsia: .systemTeal.blended(withFraction: 0.72, of: .systemPink) ?? .systemPink
    case .violet: .systemPurple
    case .gray: .systemGray
    }
  }
}

struct MenuItemAppearance: Codable, Equatable, Sendable {
  var hidden = false
  var color: MenuItemColor?
}

struct MenuAppearanceSet: Codable, Equatable, Identifiable, Sendable {
  var id = UUID()
  var name: String
  var items: [String: MenuItemAppearance] = [:]
}

struct MenuAppearanceSettings: Codable, Equatable, Sendable {
  var selectedSetID: UUID?
  var sets: [MenuAppearanceSet] = []
  var showColors = true

  var selectedSet: MenuAppearanceSet? { sets.first { $0.id == selectedSetID } }
}

struct MenuAppearanceTarget: Codable, Equatable, Identifiable, Sendable {
  let id: String
  let title: String
  let group: String
}

@MainActor @Observable final class MenuAppearancePreferences {
  private static let key = "menuAppearance.1"
  @ObservationIgnored private let defaults: UserDefaults?
  @ObservationIgnored var didChange: (() -> Void)?
  private(set) var settings: MenuAppearanceSettings
  private(set) var revision = UUID()
  var targets: [MenuAppearanceTarget] = []

  init(defaults: UserDefaults? = nil) {
    self.defaults = defaults
    settings = defaults?.data(forKey: Self.key).flatMap {
      try? JSONDecoder().decode(MenuAppearanceSettings.self, from: $0)
    } ?? .init()
  }

  func replace(_ requested: MenuAppearanceSettings) throws {
    var value = requested
    let ids = Set(value.sets.map(\.id))
    let names = Set(value.sets.map { $0.name.lowercased() })
    guard value.sets.count <= 64, ids.count == value.sets.count, names.count == value.sets.count,
      !names.contains("defaults"), value.selectedSetID.map(ids.contains) ?? true
    else { throw CraftError.invalid("Use distinct names and identifiers for up to 64 menu sets.") }
    let supported = Set(targets.map(\.id))
    for index in value.sets.indices {
      let set = value.sets[index]
      guard !set.name.isEmpty, set.name.count <= 128,
        set.name.trimmingCharacters(in: .whitespacesAndNewlines) == set.name
      else { throw CraftError.invalid("Enter a menu set name between 1 and 128 characters.") }
      for (id, item) in set.items where !supported.contains(id) {
        guard settings.sets.first(where: { $0.id == set.id })?.items[id] == item
        else { throw CraftError.invalid("This menu item cannot be customized.") }
      }
      value.sets[index].items = set.items.filter { $0.value != MenuItemAppearance() }
    }
    guard value != settings else { return }
    defaults?.set(try JSONEncoder().encode(value), forKey: Self.key)
    settings = value
    revision = UUID()
    didChange?()
  }
}
