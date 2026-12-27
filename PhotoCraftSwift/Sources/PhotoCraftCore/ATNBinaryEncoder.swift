import Foundation

/// Binary Adobe Photoshop v16 `.atn` Action Set encoder for recording & exporting
/// actions that load and play back natively inside Adobe Photoshop, Photato, and Russet.
public struct ATNV16Step: Codable, Equatable, Sendable {
  public var expanded: Bool
  public var enabled: Bool
  public var withDialog: Bool
  public var dialogOptions: UInt8
  public var eventID: String
  public var displayName: String

  public init(eventID: String, displayName: String, enabled: Bool = true,
    withDialog: Bool = false, dialogOptions: UInt8 = 0, expanded: Bool = false) {
    self.expanded = expanded
    self.enabled = enabled
    self.withDialog = withDialog
    self.dialogOptions = dialogOptions
    self.eventID = eventID
    self.displayName = displayName
  }
}

public struct ATNV16Action: Codable, Equatable, Sendable {
  public var name: String
  public var functionKey: UInt16
  public var shiftKey: Bool
  public var commandKey: Bool
  public var colorIndex: UInt16
  public var expanded: Bool
  public var steps: [ATNV16Step]

  public init(name: String, steps: [ATNV16Step], functionKey: UInt16 = 0,
    shiftKey: Bool = false, commandKey: Bool = false, colorIndex: UInt16 = 0,
    expanded: Bool = true) {
    self.name = name
    self.functionKey = functionKey
    self.shiftKey = shiftKey
    self.commandKey = commandKey
    self.colorIndex = colorIndex
    self.expanded = expanded
    self.steps = steps
  }
}

public struct ATNV16ActionSet: Codable, Equatable, Sendable {
  public var name: String
  public var expanded: Bool
  public var actions: [ATNV16Action]

  public init(name: String, actions: [ATNV16Action], expanded: Bool = true) {
    self.name = name
    self.expanded = expanded
    self.actions = actions
  }

  /// Encodes this Action Set into a valid Adobe Photoshop v16 binary `.atn` payload.
  public func encodeV16() -> Data {
    var out = Data()
    func putU16(_ v: UInt16) { out.append(UInt8(v >> 8)); out.append(UInt8(v & 0xFF)) }
    func putU32(_ v: UInt32) {
      out.append(UInt8((v >> 24) & 0xFF)); out.append(UInt8((v >> 16) & 0xFF))
      out.append(UInt8((v >> 8) & 0xFF)); out.append(UInt8(v & 0xFF))
    }
    func putUnicode(_ s: String) {
      var units = Array(s.utf16)
      units.append(0)
      putU32(UInt32(units.count))
      for u in units { putU16(u) }
    }
    func putLenStr(_ s: String) {
      let bytes = Array(s.utf8)
      putU32(UInt32(bytes.count))
      out.append(contentsOf: bytes)
    }
    putU32(16)
    putUnicode(name)
    out.append(expanded ? 1 : 0)
    putU32(UInt32(actions.count))
    for action in actions {
      putU16(action.functionKey)
      out.append(action.shiftKey ? 1 : 0)
      out.append(action.commandKey ? 1 : 0)
      putU16(action.colorIndex)
      putUnicode(action.name)
      out.append(action.expanded ? 1 : 0)
      putU32(UInt32(action.steps.count))
      for step in action.steps {
        out.append(step.expanded ? 1 : 0)
        out.append(step.enabled ? 1 : 0)
        out.append(step.withDialog ? 1 : 0)
        out.append(step.dialogOptions)
        let evBytes = Array(step.eventID.utf8)
        if evBytes.count == 4 && step.eventID.allSatisfy(\.isASCII) {
          out.append(contentsOf: "long".utf8)
          out.append(contentsOf: evBytes)
        } else {
          out.append(contentsOf: "TEXT".utf8)
          putLenStr(step.eventID)
        }
        putLenStr(step.displayName)
        putU32(0) // no descriptor payload
      }
    }
    return out
  }
}
