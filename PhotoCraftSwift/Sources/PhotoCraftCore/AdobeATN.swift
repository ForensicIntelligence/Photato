import Foundation

// MARK: - Adobe Photoshop Binary Action (.atn v16) AST & Parser

public enum PsActionReference: Equatable, Sendable {
  case property(name: String, classID: String, keyID: String)
  case classRef(name: String, classID: String)
  case enumerated(name: String, classID: String, typeID: String, value: String)
  case offset(name: String, classID: String, offset: Int32)
  case identifier(name: String, classID: String, id: Int32)
  case index(name: String, classID: String, index: Int32)
  case name(name: String, classID: String, value: String)

  public var classID: String {
    switch self {
    case .property(_, let c, _),
      .classRef(_, let c),
      .enumerated(_, let c, _, _),
      .offset(_, let c, _),
      .identifier(_, let c, _),
      .index(_, let c, _),
      .name(_, let c, _):
      return c
    }
  }
}

public indirect enum PsActionValue: Equatable, Sendable {
  case descriptor(PsActionDescriptor)
  case list([PsActionValue])
  case double(Double)
  case unitFloat(unit: String, value: Double)
  case string(String)
  case enumValue(typeID: String, value: String)
  case integer(Int32)
  case largeInteger(Int64)
  case bool(Bool)
  case classValue(name: String, classID: String)
  case reference([PsActionReference])
  case alias(Data)
  case rawData(Data)
  case pathData(Data)
  case objectArray(classID: String, itemCount: UInt32, fields: [String: [Double]])

  public var asDescriptor: PsActionDescriptor? {
    if case .descriptor(let d) = self { return d }
    return nil
  }
  public var asList: [PsActionValue]? {
    if case .list(let l) = self { return l }
    return nil
  }
  public var asDouble: Double? {
    switch self {
    case .double(let v), .unitFloat(_, let v): return v
    case .integer(let v): return Double(v)
    case .largeInteger(let v): return Double(v)
    default: return nil
    }
  }
  public var asInt: Int? {
    switch self {
    case .integer(let v): return Int(v)
    case .largeInteger(let v): return Int(v)
    case .double(let v), .unitFloat(_, let v): return Int(v.rounded())
    default: return nil
    }
  }
  public var asBool: Bool? {
    if case .bool(let b) = self { return b }
    return nil
  }
  public var asString: String? {
    if case .string(let s) = self { return s }
    return nil
  }
  public var asEnum: (typeID: String, value: String)? {
    if case .enumValue(let t, let v) = self { return (t, v) }
    return nil
  }
  public var asReferences: [PsActionReference]? {
    if case .reference(let r) = self { return r }
    return nil
  }
}

public struct PsActionDescriptor: Equatable, Sendable {
  public let name: String
  public let classID: String
  public let fields: [String: PsActionValue]

  public func descriptor(_ key: String) -> PsActionDescriptor? { fields[key]?.asDescriptor }
  public func list(_ key: String) -> [PsActionValue]? { fields[key]?.asList }
  public func double(_ key: String) -> Double? { fields[key]?.asDouble }
  public func int(_ key: String) -> Int? { fields[key]?.asInt }
  public func bool(_ key: String) -> Bool? { fields[key]?.asBool }
  public func string(_ key: String) -> String? { fields[key]?.asString }
  public func enumValue(_ key: String) -> (typeID: String, value: String)? { fields[key]?.asEnum }
  public func references(_ key: String) -> [PsActionReference]? { fields[key]?.asReferences }

  public var rgbPixel: Pixel? {
    guard let r = double("Rd  "), let g = double("Grn "), let b = double("Bl  ") else {
      return nil
    }
    let r8 = Float(min(255, max(0, Int(r.rounded())))) / 255.0
    let g8 = Float(min(255, max(0, Int(g.rounded())))) / 255.0
    let b8 = Float(min(255, max(0, Int(b.rounded())))) / 255.0
    return Pixel(r8, g8, b8, 1)
  }
}

public struct AdobeATNStep: Equatable, Sendable {
  public let expanded: Bool
  public let enabled: Bool
  public let withDialog: Bool
  public let dialogOptions: UInt8
  public let eventID: String
  public let displayName: String
  public let descriptor: PsActionDescriptor?
}

public struct AdobeATNAction: Equatable, Sendable {
  public let functionKey: UInt16
  public let shiftKey: Bool
  public let commandKey: Bool
  public let colorIndex: UInt16
  public let name: String
  public let expanded: Bool
  public let steps: [AdobeATNStep]
}

public struct AdobeATNSet: Equatable, Sendable {
  public let version: UInt32
  public let name: String
  public let expanded: Bool
  public let actions: [AdobeATNAction]

  public func findAction(named name: String) -> AdobeATNAction? {
    if let exact = actions.first(where: { $0.name == name }) { return exact }
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return actions.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed })
  }

  public static func parse(_ data: Data) throws -> AdobeATNSet {
    var cursor = ATNCursor(data)
    let version = try cursor.readUInt32()
    guard version == 16 else {
      throw CraftError.unsupported("Unsupported ATN version \(version) (expected Photoshop v16).")
    }
    let setName = try cursor.readUnicodeString()
    let expanded = try cursor.readBool()
    let actionCount = Int(try cursor.readUInt32())
    var actions: [AdobeATNAction] = []
    actions.reserveCapacity(min(actionCount, 4096))
    for _ in 0..<actionCount {
      let fnKey = try cursor.readUInt16()
      let shift = try cursor.readBool()
      let cmd = try cursor.readBool()
      let color = try cursor.readUInt16()
      let actionName = try cursor.readUnicodeString()
      let actionExpanded = try cursor.readBool()
      let stepCount = Int(try cursor.readUInt32())
      var steps: [AdobeATNStep] = []
      steps.reserveCapacity(min(stepCount, 4096))
      for _ in 0..<stepCount {
        let stepExpanded = try cursor.readBool()
        let enabled = try cursor.readBool()
        let withDialog = try cursor.readBool()
        let dialogOpts = try cursor.readUInt8()
        let form = try cursor.readFourCC()
        let eventID: String
        if form == "TEXT" {
          eventID = try cursor.readLengthPrefixedString()
        } else if form == "long" {
          eventID = try cursor.readFourCC()
        } else {
          throw CraftError.invalid("Unexpected ATN step form '\(form)' at offset \(cursor.pos).")
        }
        let displayName = try cursor.readLengthPrefixedString()
        let hasDesc = try cursor.readInt32()
        let desc: PsActionDescriptor?
        if hasDesc == -1 {
          desc = try cursor.readDescriptor()
        } else if hasDesc == 0 {
          desc = nil
        } else {
          throw CraftError.invalid("Unexpected ATN descriptor flag \(hasDesc) at offset \(cursor.pos).")
        }
        steps.append(AdobeATNStep(
          expanded: stepExpanded,
          enabled: enabled,
          withDialog: withDialog,
          dialogOptions: dialogOpts,
          eventID: eventID,
          displayName: displayName,
          descriptor: desc
        ))
      }
      actions.append(AdobeATNAction(
        functionKey: fnKey,
        shiftKey: shift,
        commandKey: cmd,
        colorIndex: color,
        name: actionName,
        expanded: actionExpanded,
        steps: steps
      ))
    }
    return AdobeATNSet(version: version, name: setName, expanded: expanded, actions: actions)
  }
}

private struct ATNCursor {
  let bytes: [UInt8]
  var pos: Int = 0

  init(_ data: Data) {
    self.bytes = Array(data)
  }

  mutating func readBytes(_ count: Int) throws -> ArraySlice<UInt8> {
    guard count >= 0, pos + count <= bytes.count else {
      throw CraftError.invalid("Unexpected EOF in ATN at offset \(pos) reading \(count) bytes.")
    }
    let slice = bytes[pos..<(pos + count)]
    pos += count
    return slice
  }

  mutating func readUInt8() throws -> UInt8 {
    let s = try readBytes(1)
    return s[s.startIndex]
  }

  mutating func readBool() throws -> Bool {
    try readUInt8() != 0
  }

  mutating func readUInt16() throws -> UInt16 {
    let s = try readBytes(2)
    let i = s.startIndex
    return (UInt16(s[i]) << 8) | UInt16(s[i + 1])
  }

  mutating func readUInt32() throws -> UInt32 {
    let s = try readBytes(4)
    let i = s.startIndex
    return (UInt32(s[i]) << 24)
      | (UInt32(s[i + 1]) << 16)
      | (UInt32(s[i + 2]) << 8)
      | UInt32(s[i + 3])
  }

  mutating func readInt32() throws -> Int32 {
    Int32(bitPattern: try readUInt32())
  }

  mutating func readInt64() throws -> Int64 {
    let hi = UInt64(try readUInt32())
    let lo = UInt64(try readUInt32())
    return Int64(bitPattern: (hi << 32) | lo)
  }

  mutating func readDouble() throws -> Double {
    let hi = UInt64(try readUInt32())
    let lo = UInt64(try readUInt32())
    return Double(bitPattern: (hi << 32) | lo)
  }

  mutating func readFourCC() throws -> String {
    let s = try readBytes(4)
    return String(bytes: s, encoding: .isoLatin1) ?? ""
  }

  mutating func readLengthPrefixedString() throws -> String {
    let n = Int(try readUInt32())
    let s = try readBytes(n)
    let trimmed = s.prefix(while: { $0 != 0 })
    return String(bytes: trimmed, encoding: .isoLatin1) ?? ""
  }

  mutating func readID() throws -> String {
    let n = Int(try readUInt32())
    let len = n == 0 ? 4 : n
    let s = try readBytes(len)
    return String(bytes: s, encoding: .isoLatin1) ?? ""
  }

  mutating func readUnicodeString() throws -> String {
    let count = Int(try readUInt32())
    let raw = try readBytes(count * 2)
    var units: [UInt16] = []
    units.reserveCapacity(count)
    var idx = raw.startIndex
    for _ in 0..<count {
      units.append((UInt16(raw[idx]) << 8) | UInt16(raw[idx + 1]))
      idx += 2
    }
    while units.last == 0 { units.removeLast() }
    return String(decoding: units, as: UTF16.self)
  }

  mutating func readDescriptor() throws -> PsActionDescriptor {
    let name = try readUnicodeString()
    let cls = try readID()
    let count = Int(try readUInt32())
    var fields: [String: PsActionValue] = [:]
    fields.reserveCapacity(count)
    for _ in 0..<count {
      let key = try readID()
      let ostype = try readFourCC()
      fields[key] = try readValue(ostype: ostype)
    }
    return PsActionDescriptor(name: name, classID: cls, fields: fields)
  }

  mutating func readValue(ostype: String) throws -> PsActionValue {
    switch ostype {
    case "Objc", "GlbO":
      return .descriptor(try readDescriptor())
    case "VlLs":
      let count = Int(try readUInt32())
      var items: [PsActionValue] = []
      items.reserveCapacity(min(count, 4096))
      for _ in 0..<count {
        let t = try readFourCC()
        items.append(try readValue(ostype: t))
      }
      return .list(items)
    case "doub":
      return .double(try readDouble())
    case "UntF":
      let unit = try readFourCC()
      let value = try readDouble()
      return .unitFloat(unit: unit, value: value)
    case "TEXT":
      return .string(try readUnicodeString())
    case "enum":
      let t = try readID()
      let v = try readID()
      return .enumValue(typeID: t, value: v)
    case "long":
      return .integer(try readInt32())
    case "comp":
      return .largeInteger(try readInt64())
    case "bool":
      return .bool(try readBool())
    case "type", "GlbC":
      let name = try readUnicodeString()
      let cls = try readID()
      return .classValue(name: name, classID: cls)
    case "obj ":
      let count = Int(try readUInt32())
      var refs: [PsActionReference] = []
      refs.reserveCapacity(min(count, 256))
      for _ in 0..<count {
        let form = try readFourCC()
        switch form {
        case "prop":
          refs.append(.property(name: try readUnicodeString(), classID: try readID(), keyID: try readID()))
        case "Clss":
          refs.append(.classRef(name: try readUnicodeString(), classID: try readID()))
        case "Enmr":
          refs.append(.enumerated(name: try readUnicodeString(), classID: try readID(), typeID: try readID(), value: try readID()))
        case "rele":
          refs.append(.offset(name: try readUnicodeString(), classID: try readID(), offset: try readInt32()))
        case "Idnt":
          refs.append(.identifier(name: try readUnicodeString(), classID: try readID(), id: try readInt32()))
        case "indx":
          refs.append(.index(name: try readUnicodeString(), classID: try readID(), index: try readInt32()))
        case "name":
          refs.append(.name(name: try readUnicodeString(), classID: try readID(), value: try readUnicodeString()))
        default:
          throw CraftError.invalid("Unknown ATN reference form '\(form)' at offset \(pos).")
        }
      }
      return .reference(refs)
    case "alis":
      let n = Int(try readUInt32())
      return .alias(Data(try readBytes(n)))
    case "tdta":
      let n = Int(try readUInt32())
      return .rawData(Data(try readBytes(n)))
    case "Pth ":
      let n = Int(try readUInt32())
      return .pathData(Data(try readBytes(n)))
    case "ObAr":
      let itemCount = try readUInt32()
      _ = try readUnicodeString()
      let classID = try readID()
      let fieldCount = Int(try readUInt32())
      var fields: [String: [Double]] = [:]
      for _ in 0..<fieldCount {
        let key = try readID()
        let ft = try readFourCC()
        guard ft == "UnFl" else {
          throw CraftError.unsupported("Unsupported ObAr field type '\(ft)' at offset \(pos).")
        }
        _ = try readFourCC()
        let n = Int(try readUInt32())
        var vals: [Double] = []
        vals.reserveCapacity(min(n, 65_536))
        for _ in 0..<n { vals.append(try readDouble()) }
        fields[key] = vals
      }
      return .objectArray(classID: classID, itemCount: itemCount, fields: fields)
    default:
      throw CraftError.unsupported("Unsupported ATN OSType '\(ostype)' at offset \(pos).")
    }
  }
}

// MARK: - Native Adobe ATN Playback Engine for CraftDocument

public struct AdobeATNPlaybackReport: Sendable {
  public let actionName: String
  public let totalSteps: Int
  public var executedSteps: Int = 0
  public var skippedDisabled: Int = 0
  public var warnings: [String] = []
}

public enum AdobeATNPlayer {
  /// Executes an `AdobeATNAction` non-interactively onto `document` (matching Photoshop `DialogModes.NO`).
  @discardableResult
  public static func play(
    _ action: AdobeATNAction,
    on document: inout CraftDocument
  ) -> AdobeATNPlaybackReport {
    var report = AdobeATNPlaybackReport(actionName: action.name, totalSteps: action.steps.count)
    if document.activeLayerID == nil {
      document.activeLayerID = document.layers.last?.id
    }
    for (idx, step) in action.steps.enumerated() {
      if !step.enabled {
        report.skippedDisabled += 1
        continue
      }
      do {
        try executeStep(step, on: &document)
        report.executedSteps += 1
      } catch {
        report.warnings.append("step \(idx) (\(step.eventID) / \(step.displayName)): \(error.localizedDescription)")
      }
    }
    return report
  }

  private static func executeStep(_ step: AdobeATNStep, on document: inout CraftDocument) throws {
    switch step.eventID {
    case "make", "Mk  ":
      try execMake(step.descriptor, on: &document)
    case "set", "setd":
      try execSet(step.descriptor, on: &document)
    case "select", "slct":
      try execSelect(step.descriptor, on: &document)
    case "duplicate", "Dplc":
      try execDuplicate(step.descriptor, on: &document)
    case "delete", "Dlt ":
      execDelete(on: &document)
    case "denoise":
      try execDenoise(step.descriptor, on: &document)
    case "sharpen", "Shrp":
      try applyFilter(RasterFilter(.sharpen), on: &document)
    case "sharpenMore", "ShrM":
      try applyFilter(RasterFilter(.sharpenMore), on: &document)
    case "sharpenEdges", "ShrE":
      try applyFilter(RasterFilter(.sharpenEdges), on: &document)
    case "despeckle", "Dspc":
      try applyFilter(RasterFilter(.despeckle), on: &document)
    case "blur", "Blr ":
      try applyFilter(RasterFilter(.blur), on: &document)
    case "blurMore", "BlrM":
      try applyFilter(RasterFilter(.blurMore), on: &document)
    case "gaussianBlur", "GsnB":
      var f = RasterFilter(.gaussianBlur)
      f.radius = max(0.1, step.descriptor?.double("Rds ") ?? 1.0)
      try applyFilter(f, on: &document)
    case "boxBlur", "boxblur":
      var f = RasterFilter(.boxBlur)
      f.radius = max(1.0, (step.descriptor?.double("Rds ") ?? 1.0).rounded())
      try applyFilter(f, on: &document)
    case "unsharpMask", "UnsM":
      var f = RasterFilter(.unsharpMask)
      f.amount = step.descriptor?.double("Amnt") ?? 50.0
      f.radius = max(0.1, step.descriptor?.double("Rds ") ?? 1.0)
      f.threshold = max(0.0, step.descriptor?.double("Thsh") ?? 0.0)
      try applyFilter(f, on: &document)
    case "highPass", "HghP":
      var f = RasterFilter(.highPass)
      f.radius = max(0.1, step.descriptor?.double("Rds ") ?? 10.0)
      try applyFilter(f, on: &document)
    default:
      throw CraftError.unsupported("Unsupported action event '\(step.eventID)'.")
    }
  }

  /// Inserts a new layer matching both Photoshop's active-group placement rule and Photato's
  /// bottom-to-top contiguous hierarchy invariant (group children immediately precede their folder).
  private static func insertNewLayer(
    name: String,
    content: LayerContent,
    into document: inout CraftDocument
  ) -> UUID {
    var layer = Layer(name: name, content: content)
    let insertIdx: Int
    if let activeID = document.activeLayerID,
      let pos = document.layers.firstIndex(where: { $0.id == activeID })
    {
      if document.layers[pos].isGroup {
        // Insert immediately before the group folder as the group's topmost child.
        layer.parentID = activeID
        insertIdx = pos
      } else {
        // Insert immediately above the active layer, sharing the same parent group.
        layer.parentID = document.layers[pos].parentID
        insertIdx = pos + 1
      }
    } else {
      insertIdx = document.layers.count
    }
    document.layers.insert(layer, at: min(insertIdx, document.layers.count))
    document.activeLayerID = layer.id
    return layer.id
  }

  private static func execMake(_ desc: PsActionDescriptor?, on document: inout CraftDocument) throws {
    guard let d = desc else { throw CraftError.invalid("Make step missing descriptor.") }
    let targetClass = d.references("null")?.first?.classID ?? ""
    let usng = d.descriptor("Usng")

    let newID: UUID
    switch targetClass {
    case "layerSection":
      let name = usng?.string("Nm  ") ?? "Group 1"
      newID = insertNewLayer(name: name, content: .group(GroupContent(passThrough: true)), into: &document)
    case "contentLayer":
      guard let u = usng, let ty = u.descriptor("Type") else {
        throw CraftError.invalid("contentLayer Make missing Usng/Type.")
      }
      switch ty.classID {
      case "solidColorLayer":
        let px = ty.descriptor("Clr ")?.rgbPixel ?? .black
        let name = u.string("Nm  ") ?? "Color Fill 1"
        newID = insertNewLayer(name: name, content: .fill(px), into: &document)
      case "gradientLayer":
        let fill = parseGradientFill(ty)
        let name = u.string("Nm  ") ?? "Gradient Fill 1"
        newID = insertNewLayer(name: name, content: .gradientFill(fill), into: &document)
      default:
        throw CraftError.unsupported("Unsupported contentLayer Type '\(ty.classID)'.")
      }
    case "AdjL", "adjustmentLayer":
      guard let u = usng, let ty = u.descriptor("Type") else {
        throw CraftError.invalid("AdjL Make missing Usng/Type.")
      }
      let (defaultName, adj) = try parseAdjustment(ty)
      let name = u.string("Nm  ") ?? defaultName
      newID = insertNewLayer(name: name, content: .adjustment(adj), into: &document)
    case "Lyr ", "layer":
      let name = usng?.string("Nm  ") ?? "Layer 1"
      let surf = try Surface(width: document.width, height: document.height, depth: document.depth, fill: .clear)
      newID = insertNewLayer(name: name, content: .raster(surf), into: &document)
    default:
      throw CraftError.unsupported("Unsupported Make target class '\(targetClass)'.")
    }

    if let u = usng {
      applyLayerProperties(u, to: newID, in: &document)
    }
  }

  private static func execSet(_ desc: PsActionDescriptor?, on document: inout CraftDocument) throws {
    guard let d = desc else { throw CraftError.invalid("Set step missing descriptor.") }
    guard let targetID = resolveTargetLayer(d.references("null"), in: document) ?? document.activeLayerID else {
      throw CraftError.invalid("Set step has no target layer.")
    }
    if let toDesc = d.descriptor("T   ") {
      applyLayerProperties(toDesc, to: targetID, in: &document)
    }
  }

  private static func applyLayerProperties(
    _ props: PsActionDescriptor,
    to layerID: UUID,
    in document: inout CraftDocument
  ) {
    guard let idx = document.layers.firstIndex(where: { $0.id == layerID }) else { return }
    if let name = props.string("Nm  ") {
      document.layers[idx].name = name
      if document.layers[idx].background == true {
        document.layers[idx].background = false
      }
    }
    if let opct = props.double("Opct") {
      document.layers[idx].opacity = unit(Float(opct / 100.0))
    }
    if let vis = props.bool("Vsbl") {
      document.layers[idx].visible = vis
    }
    if let modeKey = props.enumValue("Md  ")?.value {
      if modeKey == "passThrough" || modeKey == "pass" {
        if case .group(var g) = document.layers[idx].content {
          g.passThrough = true
          document.layers[idx].content = .group(g)
        }
        document.layers[idx].blendMode = .normal
      } else if let bm = mapBlendMode(modeKey) {
        if case .group(var g) = document.layers[idx].content {
          g.passThrough = false
          document.layers[idx].content = .group(g)
        }
        document.layers[idx].blendMode = bm
      }
    }
  }

  private static func execSelect(_ desc: PsActionDescriptor?, on document: inout CraftDocument) throws {
    guard let d = desc, let refs = d.references("null") else { return }
    if let id = resolveTargetLayer(refs, in: document) {
      document.activeLayerID = id
    } else {
      throw CraftError.invalid("Select target layer not found (kept current active layer).")
    }
  }

  private static func resolveTargetLayer(
    _ refs: [PsActionReference]?,
    in document: CraftDocument
  ) -> UUID? {
    guard let first = refs?.first else { return nil }
    switch first {
    case .enumerated(_, _, _, let val):
      switch val {
      case "Trgt": return document.activeLayerID
      case "Frnt": return document.layers.last?.id
      case "Back": return document.layers.first?.id
      case "Frwr":
        guard let cur = document.activeLayerID,
          let pos = document.layers.firstIndex(where: { $0.id == cur }),
          pos + 1 < document.layers.count
        else { return nil }
        return document.layers[pos + 1].id
      case "Bckw":
        guard let cur = document.activeLayerID,
          let pos = document.layers.firstIndex(where: { $0.id == cur }),
          pos > 0
        else { return nil }
        return document.layers[pos - 1].id
      default:
        return document.activeLayerID
      }
    case .name(_, _, let name):
      return document.layers.last(where: { $0.name == name })?.id
    case .index(_, _, let idx):
      let i = max(0, Int(idx) - 1)
      return i < document.layers.count ? document.layers[i].id : nil
    default:
      return document.activeLayerID
    }
  }

  private static func execDuplicate(_ desc: PsActionDescriptor?, on document: inout CraftDocument) throws {
    guard let targetID = resolveTargetLayer(desc?.references("null"), in: document) ?? document.activeLayerID,
      let pos = document.layers.firstIndex(where: { $0.id == targetID })
    else {
      throw CraftError.invalid("Duplicate step has no target layer.")
    }
    var copy = document.layers[pos]
    copy.id = UUID()
    copy.background = false
    copy.name = desc?.string("Nm  ") ?? "\(copy.name) copy"
    document.layers.insert(copy, at: pos + 1)
    document.activeLayerID = copy.id
  }

  private static func execDelete(on document: inout CraftDocument) {
    guard let activeID = document.activeLayerID,
      let pos = document.layers.firstIndex(where: { $0.id == activeID })
    else { return }
    document.layers.remove(at: pos)
    if pos > 0 {
      document.activeLayerID = document.layers[pos - 1].id
    } else {
      document.activeLayerID = document.layers.last?.id
    }
  }

  private static func execDenoise(_ desc: PsActionDescriptor?, on document: inout CraftDocument) throws {
    var settings = ReduceNoiseSettings()
    if let d = desc {
      if let clns = d.double("ClNs") { settings.reduceColorNoise = clns }
      if let shrp = d.double("Shrp") { settings.sharpenDetails = shrp }
      if let jpeg = d.bool("removeJPEGArtifact") { settings.removeJpegArtifact = jpeg }
      if let list = d.list("channelDenoise") {
        for item in list {
          guard let ch = item.asDescriptor else { continue }
          let isComposite = ch.references("Chnl")?.first.map {
            if case .enumerated(_, _, _, let v) = $0 { return v == "Cmps" }
            return false
          } ?? false
          if isComposite {
            if let amnt = ch.double("Amnt") { settings.strength = amnt }
            if let edgf = ch.double("EdgF") { settings.preserveDetails = edgf }
          }
        }
      }
    }
    var filter = RasterFilter(.reduceNoise)
    filter.denoise = settings
    try applyFilter(filter, on: &document)
  }

  private static func applyFilter(_ filter: RasterFilter, on document: inout CraftDocument) throws {
    guard let activeID = document.activeLayerID else {
      throw CraftError.invalid("Filter step has no active layer.")
    }
    try RasterFilterEngine.apply(filter, to: activeID, in: &document)
  }

  private static func parseGradientFill(_ ty: PsActionDescriptor) -> GradientFill {
    var placement = GradientPlacement()
    switch ty.enumValue("Type")?.value {
    case "Lnr ": placement.style = .linear
    case "Rdl ": placement.style = .radial
    case "Angl": placement.style = .angle
    case "Rflc": placement.style = .reflected
    case "Dmnd": placement.style = .diamond
    default: placement.style = .linear
    }
    placement.angle = Float(ty.double("Angl") ?? 90.0)
    placement.scale = Float(max(0.001, (ty.double("Scl ") ?? 100.0) / 100.0))
    if let ofst = ty.descriptor("Ofst") {
      placement.offsetX = Float((ofst.double("Hrzn") ?? 0.0) / 100.0)
      placement.offsetY = Float((ofst.double("Vrtc") ?? 0.0) / 100.0)
    }
    placement.reverse = ty.bool("Rvrs") ?? false
    let aligned = ty.bool("Algn") ?? true
    let dither = ty.bool("Dthr") ?? false
    let def = ty.descriptor("Grad").map(parseGradientDefinition) ?? .blackToWhite
    return GradientFill(gradient: def, placement: placement, aligned: aligned, dither: dither)
  }

  private static func parseGradientDefinition(_ g: PsActionDescriptor) -> GradientDefinition {
    let name = g.string("Nm  ") ?? "Custom"
    let smoothness = unit(Float((g.double("Intr") ?? 4096.0) / 4096.0))
    let method: GradientMethod
    switch g.enumValue("gradientInterpolationMethodType")?.value {
    case "Lnr ", "Linear": method = .linear
    case "Prcp", "Perceptual": method = .perceptual
    default: method = .classic
    }

    var colorStops: [GradientColorStop] = []
    if let list = g.list("Clrs") {
      for item in list {
        guard let cs = item.asDescriptor else { continue }
        let loc = unit(Float((cs.double("Lctn") ?? 0.0) / 4096.0))
        let mid = min(0.95, max(0.05, Float((cs.double("Mdpn") ?? 50.0) / 100.0)))
        let px = cs.descriptor("Clr ")?.rgbPixel ?? .black
        colorStops.append(GradientColorStop(loc, .rgb(px), midpoint: mid))
      }
    }
    colorStops.sort(by: { $0.position < $1.position })
    if colorStops.isEmpty {
      colorStops = [GradientColorStop(0, .rgb(.black)), GradientColorStop(1, .rgb(.white))]
    }

    var opacityStops: [GradientOpacityStop] = []
    if let list = g.list("Trns") {
      for item in list {
        guard let ts = item.asDescriptor else { continue }
        let loc = unit(Float((ts.double("Lctn") ?? 0.0) / 4096.0))
        let mid = min(0.95, max(0.05, Float((ts.double("Mdpn") ?? 50.0) / 100.0)))
        let op = unit(Float((ts.double("Opct") ?? 100.0) / 100.0))
        opacityStops.append(GradientOpacityStop(loc, op, midpoint: mid))
      }
    }
    opacityStops.sort(by: { $0.position < $1.position })
    if opacityStops.isEmpty {
      opacityStops = [GradientOpacityStop(0, 1), GradientOpacityStop(1, 1)]
    }

    return GradientDefinition(
      name: name,
      colors: colorStops,
      opacity: opacityStops,
      smoothness: smoothness,
      method: method
    )
  }

  private static func parseAdjustment(_ ty: PsActionDescriptor) throws -> (String, Adjustment) {
    switch ty.classID {
    case "SlcC", "selectiveColor":
      var adj = ClassicAdjustment(.selectiveColor)
      adj.relative = ty.enumValue("Mthd")?.value != "Absl"
      if let list = ty.list("ClrC") {
        for item in list {
          guard let c = item.asDescriptor, let key = c.enumValue("Clrs")?.value else { continue }
          let idx: Int?
          switch key {
          case "Rds ": idx = 0
          case "Ylws": idx = 1
          case "Grns": idx = 2
          case "Cyns": idx = 3
          case "Bls ": idx = 4
          case "Mgnt": idx = 5
          case "Whts": idx = 6
          case "Ntrl": idx = 7
          case "Blks": idx = 8
          default: idx = nil
          }
          if let idx {
            adj.adjustments[idx] = [
              min(100, max(-100, c.int("Cyn ") ?? 0)),
              min(100, max(-100, c.int("Mgnt") ?? 0)),
              min(100, max(-100, c.int("Ylw ") ?? 0)),
              min(100, max(-100, c.int("Blck") ?? 0)),
            ]
          }
        }
      }
      return ("Selective Color 1", .classic(adj))

    case "ClrB", "colorBalance":
      func triplet(_ key: String) -> ColorBalanceValues {
        guard let list = ty.list(key), list.count >= 3 else { return .init() }
        return ColorBalanceValues(
          cyanRed: min(100, max(-100, list[0].asInt ?? 0)),
          magentaGreen: min(100, max(-100, list[1].asInt ?? 0)),
          yellowBlue: min(100, max(-100, list[2].asInt ?? 0))
        )
      }
      let cb = ColorBalanceAdjustment(
        shadows: triplet("ShdL"),
        midtones: triplet("MdtL"),
        highlights: triplet("HghL"),
        preserveLuminosity: ty.bool("PrsL") ?? true
      )
      return ("Color Balance 1", .colorBalance(cb))

    case "Crvs", "curves":
      var curves = CurvesAdjustment()
      if let list = ty.list("Adjs") {
        for item in list {
          guard let adj = item.asDescriptor else { continue }
          let chKey: String
          if let first = adj.references("Chnl")?.first, case .enumerated(_, _, _, let v) = first {
            chKey = v
          } else {
            chKey = "Cmps"
          }
          var pts: [CurvePoint] = []
          if let crv = adj.list("Crv ") {
            for pVal in crv {
              guard let p = pVal.asDescriptor else { continue }
              let x = min(255, max(0, p.int("Hrzn") ?? 0))
              let y = min(255, max(0, p.int("Vrtc") ?? 0))
              pts.append(CurvePoint(x, y))
            }
          }
          if pts.count >= 2 {
            let ch = CurveChannel(pts)
            switch chKey {
            case "Cmps": curves.rgb = ch
            case "Rd  ": curves.red = ch
            case "Grn ": curves.green = ch
            case "Bl  ": curves.blue = ch
            default: break
            }
          }
        }
      }
      return ("Curves 1", .curves(curves))

    case "ChnM", "channelMixer":
      var adj = ClassicAdjustment(.channelMixer)
      let mono = ty.bool("Mnch") ?? false
      adj.monochrome = mono
      func readRow(_ key: String, diag: Int) -> [Int] {
        var row = [0, 0, 0, 0]
        row[diag] = 100
        if let c = ty.descriptor(key) {
          row[0] = min(200, max(-200, c.int("Rd  ") ?? 0))
          row[1] = min(200, max(-200, c.int("Grn ") ?? 0))
          row[2] = min(200, max(-200, c.int("Bl  ") ?? 0))
          row[3] = min(200, max(-200, c.int("Cnst") ?? 0))
        }
        return row
      }
      let r0 = mono
        ? (ty.descriptor("Gry ").map { c in
          [
            min(200, max(-200, c.int("Rd  ") ?? 40)),
            min(200, max(-200, c.int("Grn ") ?? 40)),
            min(200, max(-200, c.int("Bl  ") ?? 20)),
            min(200, max(-200, c.int("Cnst") ?? 0)),
          ]
        } ?? readRow("Rd  ", diag: 0))
        : readRow("Rd  ", diag: 0)
      adj.matrix = [r0, readRow("Grn ", diag: 1), readRow("Bl  ", diag: 2)]
      return ("Channel Mixer 1", .classic(adj))

    case "Invr", "invert":
      return ("Invert 1", .invert)

    default:
      throw CraftError.unsupported("Unsupported adjustment layer Type '\(ty.classID)'.")
    }
  }

  public static func mapBlendMode(_ key: String) -> BlendMode? {
    switch key {
    case "Nrml", "norm": return .normal
    case "Dslv", "diss": return .dissolve
    case "Drkn", "dark": return .darken
    case "Mltp", "mul ": return .multiply
    case "CBrn", "ClrB", "idiv": return .colorBurn
    case "linearBurn", "LnrB", "lbrn": return .linearBurn
    case "darkerColor", "dkCl": return .darkerColor
    case "Lghn", "lite": return .lighten
    case "Scrn", "scrn": return .screen
    case "CDdg", "ClrD", "div ": return .colorDodge
    case "linearDodge", "LnrD", "lddg": return .linearDodge
    case "lighterColor", "lgCl": return .lighterColor
    case "Ovrl", "over": return .overlay
    case "SftL", "sLit": return .softLight
    case "HrdL", "hLit": return .hardLight
    case "vividLight", "VvdL", "vLit": return .vividLight
    case "linearLight", "LnrL", "lLit": return .linearLight
    case "pinLight", "PnLt", "pLit": return .pinLight
    case "hardMix", "HrdM", "hMix": return .hardMix
    case "Dfrn", "diff": return .difference
    case "Xclu", "Excl", "smud": return .exclusion
    case "blendSubtraction", "Sbtr", "fsub": return .subtract
    case "blendDivide", "Dvde", "fdiv": return .divide
    case "H   ", "hue ": return .hue
    case "Strt", "sat ": return .saturation
    case "Clr ", "colr": return .color
    case "Lmns", "lum ": return .luminosity
    default: return nil
    }
  }
}
