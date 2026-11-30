import AppKit
import Foundation
import Observation
import PhotoCraftCore

struct EditorKeyEquivalent: Codable, Equatable, Hashable, Sendable {
  let key: String
  let modifierBits: UInt

  static let supportedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

  init?(key: String, modifiers: NSEvent.ModifierFlags) {
    guard key.unicodeScalars.count == 1 else { return nil }
    let supported = modifiers.intersection(Self.supportedModifiers)
    let lower = key.lowercased()
    let upperCase = lower != key && lower.unicodeScalars.count == 1
    self.key = upperCase ? lower : key
    modifierBits = (upperCase ? supported.union(.shift) : supported).rawValue
  }

  init?(event: NSEvent, allowRepeat: Bool = false) {
    guard allowRepeat || !event.isARepeat,
      let key = event.charactersIgnoringModifiers else { return nil }
    self.init(key: key, modifiers: event.modifierFlags)
  }

  var modifiers: NSEvent.ModifierFlags { .init(rawValue: modifierBits) }
  var isToolLetter: Bool {
    modifierBits == 0 && (97...122).contains(key.unicodeScalars.first?.value ?? 0)
  }
  var isFunctionKey: Bool {
    let value = key.unicodeScalars.first?.value ?? 0
    return (UInt32(NSF1FunctionKey)...UInt32(NSF20FunctionKey)).contains(value)
  }
  var canAssignToMenu: Bool { modifiers.contains(.command) || modifiers.contains(.control) || isFunctionKey }

  var title: String {
    let prefix: [(NSEvent.ModifierFlags, String)] = [
      (.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘"),
    ]
    return prefix.filter { modifiers.contains($0.0) }.map(\.1).joined() + keyTitle
  }

  private var keyTitle: String {
    if isFunctionKey, let scalar = key.unicodeScalars.first {
      return "F\(scalar.value - UInt32(NSF1FunctionKey) + 1)"
    }
    switch key {
    case "\u{1b}": return "Escape"
    case "\u{7f}": return "Delete"
    case "\r": return "Return"
    case "\t": return "Tab"
    case " ": return "Space"
    default: return key.uppercased()
    }
  }
}

struct KeyboardShortcutTarget: Equatable, Identifiable {
  enum Scope: String, CaseIterable {
    case menus = "Application Menus"
    case panelMenus = "Panel Menus"
    case tools = "Tools"
    case taskspaces = "Taskspaces"
  }

  let id: String
  let title: String
  let group: String
  let scope: Scope
  let factory: EditorKeyEquivalent?
  var factoryAliases: [EditorKeyEquivalent] = []
  var sharedAssignmentID: String? = nil

  var assignmentID: String { sharedAssignmentID ?? id }

  func accepts(_ key: EditorKeyEquivalent) -> Bool {
    switch scope {
    case .menus, .panelMenus: return key.canAssignToMenu
    case .tools: return key.isToolLetter
    case .taskspaces:
      return key.canAssignToMenu || key.isToolLetter
        || (key.modifiers.isEmpty && ["[", "]"].contains(key.key))
    }
  }

  var recordingInstruction: String {
    switch scope {
    case .menus, .panelMenus: "Use a function key or include Command or Control."
    case .tools: "Use a single letter for a tool."
    case .taskspaces: "Use a letter, bracket, function key, or a shortcut with Command or Control."
    }
  }
}

enum KeyboardShortcutAssignment: Codable, Equatable, Sendable {
  case key(EditorKeyEquivalent)
  case clear

  init(from decoder: any Decoder) throws {
    let value = try decoder.singleValueContainer()
    self = value.decodeNil() ? .clear : .key(try value.decode(EditorKeyEquivalent.self))
  }

  func encode(to encoder: any Encoder) throws {
    var value = encoder.singleValueContainer()
    switch self {
    case .key(let binding): try value.encode(binding)
    case .clear: try value.encodeNil()
    }
  }
}

struct KeyboardShortcutSet: Codable, Equatable, Identifiable, Sendable {
  var id = UUID()
  var name: String
  var assignments: [String: KeyboardShortcutAssignment] = [:]
  var shiftCyclesTools = true
}

struct KeyboardShortcutSettings: Codable, Equatable, Sendable {
  var selectedSetID: UUID?
  var sets: [KeyboardShortcutSet] = []

  var selectedSet: KeyboardShortcutSet? {
    sets.first { $0.id == selectedSetID }
  }
}

@MainActor @Observable final class KeyboardShortcutPreferences {
  private static let key = "keyboardShortcuts.1"
  @ObservationIgnored private let defaults: UserDefaults?
  @ObservationIgnored var didChange: (() -> Void)?
  private(set) var settings: KeyboardShortcutSettings
  private(set) var revision = UUID()
  var targets: [KeyboardShortcutTarget] = []

  init(defaults: UserDefaults? = nil) {
    self.defaults = defaults
    settings = defaults?.data(forKey: Self.key).flatMap {
      try? JSONDecoder().decode(KeyboardShortcutSettings.self, from: $0)
    } ?? .init()
  }

  func replace(_ value: KeyboardShortcutSettings, targets: [KeyboardShortcutTarget]) throws {
    var value = value
    let byID = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0) })
    for index in value.sets.indices {
      var assignments: [String: KeyboardShortcutAssignment] = [:]
      for (id, assignment) in value.sets[index].assignments {
        let assignmentID = byID[id]?.assignmentID ?? id
        if let other = assignments[assignmentID], assignment != other {
          throw CraftError.invalid("Two menu entries for the same command have different shortcuts.")
        }
        assignments[assignmentID] = assignment
      }
      value.sets[index].assignments = assignments
    }
    guard value != settings else { return }
    let ids = Set(value.sets.map(\.id))
    let names = Set(value.sets.map { $0.name.lowercased() })
    guard ids.count == value.sets.count, names.count == value.sets.count,
      !names.contains("defaults"), value.selectedSetID.map(ids.contains) ?? true
    else { throw CraftError.invalid("Each shortcut set needs a unique name and identifier.") }
    for set in value.sets {
      guard !set.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw CraftError.invalid("Enter a name for each shortcut set.")
      }
      for (id, assignment) in set.assignments {
        guard let target = byID[id] else {
          if settings.sets.first(where: { $0.id == set.id })?.assignments[id] == assignment { continue }
          throw CraftError.invalid("That command or tool does not have an editable shortcut.")
        }
        guard case .key(let key) = assignment else { continue }
        guard EditorKeyEquivalent(key: key.key, modifiers: key.modifiers) == key,
          target.accepts(key)
        else { throw CraftError.invalid("The shortcut for \(target.title) is invalid.") }
        guard set.conflicts(for: key, assigning: target, among: targets).isEmpty else {
          throw CraftError.invalid("Resolve the shortcut conflict for \(target.title).")
        }
      }
    }
    let data = try JSONEncoder().encode(value)
    defaults?.set(data, forKey: Self.key)
    settings = value
    revision = UUID()
    didChange?()
  }

  func toolKey(_ tool: WorkspaceTool) -> String {
    effectiveToolKey(id: tool.id, factory: tool.shortcut.lowercased())
  }
}

extension KeyboardShortcutSet {
  func bindings(for target: KeyboardShortcutTarget) -> [EditorKeyEquivalent] {
    switch assignments[target.assignmentID] {
    case .key(let binding): return [binding]
    case .clear: return []
    case nil: return [target.factory].compactMap { $0 } + target.factoryAliases
    }
  }

  func conflicts(for binding: EditorKeyEquivalent, assigning target: KeyboardShortcutTarget,
    among targets: [KeyboardShortcutTarget]) -> [KeyboardShortcutTarget] {
    var seen = Set<String>()
    return targets.filter { other in
      guard other.assignmentID != target.assignmentID else { return false }
      if target.scope == .taskspaces || other.scope == .taskspaces {
        guard target.scope == other.scope, target.group == other.group else { return false }
      }
      if target.scope == .tools && other.scope == .tools && target.group == other.group {
        return false
      }
      return bindings(for: other).contains(binding) && seen.insert(other.assignmentID).inserted
    }
  }
}
