import Foundation
import PhotoCraftCore

/// Interchange for Adobe's ordered Camera Raw mask groups.
enum RawLinearMaskXMP {
  private static let crs = "http://ns.adobe.com/camera-raw-settings/1.0/"
  private static let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  static let field = "MaskGroupBasedCorrections"
  static let deleteField = "MaskDeleteOption"
  static let mergeField = "MaskMergeOption"

  private static func adjustmentField(_ key: RawLinearMask.Adjustment) -> String {
    switch key {
    case .exposure, .contrast, .highlights, .shadows, .whites, .blacks, .clarity:
      "Local\(key.title)2012"
    case .temperature, .tint, .saturation, .texture, .dehaze, .sharpness:
      "Local\(key.title)"
    }
  }

  static func read(_ data: Data, includingDetectorRecipes: Bool = false) throws -> [RawLinearMask]? {
    let document = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
    guard let list = try groupList(in: document) else { return nil }
    let entries = elements(list, named: "li", uri: rdf)
    let masks = try entries.compactMap { try readCorrection($0, includingDetectorRecipes: includingDetectorRecipes) }
    if includingDetectorRecipes && masks.isEmpty && !entries.isEmpty { return nil }
    return masks
  }

  /// Keep unrepresented correction records from the input packet in place.
  static func write(_ masks: [RawLinearMask], into packet: Data, clearsMasksWhenEmpty: Bool = false,
    includingDetectorRecipes: Bool = false) throws -> Data {
    let document = try XMLDocument(data: packet, options: [.nodeLoadExternalEntitiesNever])
    let clearsMasks = masks.isEmpty && clearsMasksWhenEmpty
    let group: XMLElement
    if let existing = try groupList(in: document) {
      group = existing
    } else {
      if masks.isEmpty {
        return clearsMasks ? try writeClearMaskFlag(in: document) : packet
      }
      let description = try rootDescription(in: document)
      let property = XMLElement(name: "crs:\(field)", uri: crs)
      property.addNamespace(XMLNode.namespace(withName: "crs", stringValue: crs) as! XMLNode)
      group = XMLElement(name: "rdf:Seq", uri: rdf)
      property.addChild(group)
      description.addChild(property)
    }
    let prior = try elements(group, named: "li", uri: rdf).compactMap { element -> (XMLElement, RawLinearMask)? in
      try readCorrection(element, includingDetectorRecipes: includingDetectorRecipes).map { (element, $0) }
    }
    if prior.map(\.1) == masks && !clearsMasks { return packet }
    guard masks.allSatisfy({ canWrite($0, includingDetectorRecipes: includingDetectorRecipes) }) else {
      throw CraftError.unsupported("Saving this Camera Raw color sample to XMP requires a supported color model.")
    }
    var remaining = Dictionary(uniqueKeysWithValues: masks.map { ($0.id, $0) })
    var retained: [UUID: XMLElement] = [:]
    for (element, original) in prior {
      guard let replacement = remaining.removeValue(forKey: original.id) else {
        element.detach()
        continue
      }
      if replacement != original {
        write(replacement, into: element)
      }
      retained[original.id] = element
    }
    // Keep opaque corrections in place and insert new masks before their next
    // retained neighbor, so duplicating a group also preserves its stack position.
    var following: XMLElement?
    for mask in masks.reversed() {
      if let element = retained[mask.id] {
        following = element
        continue
      }
      let item = XMLElement(name: "rdf:li", uri: rdf)
      write(mask, into: item)
      if let following {
        group.insertChild(item, at: following.index)
      } else {
        group.addChild(item)
      }
      following = item
    }
    if clearsMasks, elements(group, named: "li", uri: rdf).isEmpty {
      group.parent?.detach()
      return try writeClearMaskFlag(in: document)
    }
    return try serialized(document)
  }

  private static func rootDescription(in document: XMLDocument) throws -> XMLElement {
    let nodes = try document.nodes(forXPath: "//*[local-name()='RDF']/*[local-name()='Description']")
    guard let description = nodes.compactMap({ $0 as? XMLElement })
      .first(where: { $0.uri == rdf && $0.parent?.uri == rdf }) else {
      throw CraftError.invalid("The XMP packet has no Camera Raw description.")
    }
    return description
  }

  private static func writeClearMaskFlag(in document: XMLDocument) throws -> Data {
    let description = try rootDescription(in: document)
    for (name, value) in [(mergeField, "0"), (deleteField, "1")] {
      description.attributes?.filter { $0.localName == name && $0.uri == crs }.forEach { $0.detach() }
      elements(description, named: name, uri: crs).forEach { $0.detach() }
      let attribute = XMLNode.attribute(withName: "crs:\(name)", uri: crs, stringValue: value) as! XMLNode
      description.addAttribute(attribute)
    }
    return try serialized(document)
  }

  private static func serialized(_ document: XMLDocument) throws -> Data {
    let data = document.xmlData(options: [.nodeCompactEmptyElement])
    guard data.count <= CameraRawXMP.maximumBytes else {
      throw CraftError.invalid("The Camera Raw XMP exceeds its metadata size limit.")
    }
    return data
  }

  private static func groupList(in document: XMLDocument) throws -> XMLElement? {
    let property = try document.nodes(forXPath: "//*[local-name()='\(field)']")
      .compactMap { $0 as? XMLElement }.first { $0.uri == crs }
    return property.flatMap { elements($0, named: "Seq", uri: rdf).first }
  }

  private static func elements(_ node: XMLElement, named name: String, uri: String) -> [XMLElement] {
    (node.children ?? []).compactMap { $0 as? XMLElement }.filter { $0.localName == name && $0.uri == uri }
  }

  private static func structure(_ item: XMLElement) -> XMLElement {
    elements(item, named: "Description", uri: rdf).first ?? item
  }

  private static func value(_ name: String, in node: XMLElement) -> String? {
    node.attributes?.first { $0.localName == name && $0.uri == crs }?.stringValue
      ?? elements(node, named: name, uri: crs).first?.stringValue
  }

  private static func identifier(_ string: String?) -> UUID? {
    guard let string else { return nil }
    if let id = UUID(uuidString: string) { return id }
    guard string.utf8.count == 32, string.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
      return nil
    }
    let bytes = Array(string.utf8)
    let ranges = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32]
    return UUID(uuidString: ranges.map { String(decoding: bytes[$0], as: UTF8.self) }.joined(separator: "-"))
  }

  private static func hasUnsupportedAdjustments(_ item: XMLElement, supported: Set<String>) -> Bool {
    let names = (item.attributes ?? []) + (item.children ?? [])
    return names.contains { field in
      guard field.uri == crs, let name = field.localName, name.hasPrefix("Local"),
        !supported.contains(name), name != "LocalCurveRefineSaturation" else { return false }
      guard let text = field.stringValue, let number = Double(text) else { return true }
      return number != 0
    }
  }

  private static func readCorrection(_ item: XMLElement, includingDetectorRecipes: Bool = false) throws
    -> RawLinearMask? {
    let correction = structure(item)
    let keys = RawLinearMask.Adjustment.allCases
    guard value("What", in: correction) == "Correction",
      !hasUnsupportedAdjustments(correction, supported: Set(keys.map(adjustmentField))),
      let id = identifier(value("CorrectionSyncID", in: correction)),
      let property = elements(correction, named: "CorrectionMasks", uri: crs).first,
      let list = elements(property, named: "Seq", uri: rdf).first else { return nil }
    let parts = elements(list, named: "li", uri: rdf)
    let components = parts.compactMap { readComponent(structure($0), includingDetectorRecipes: includingDetectorRecipes) }
    guard components.count == parts.count, let primary = components.first else { return nil }
    let name = value("CorrectionName", in: correction) ?? "Mask"
    let amount = value("CorrectionAmount", in: correction).flatMap(Float.init) ?? 1
    let compound = components.count > 1 || primary.operation != .add
    let enabled = flag("CorrectionActive", in: correction, default: true) && (compound || primary.enabled)
    var mask = RawLinearMask(id: id, gradientID: primary.id, name: name, gradientName: primary.name,
      full: primary.full, zero: primary.zero, inverted: primary.inverted, enabled: enabled, amount: amount,
      radial: primary.radial, primaryOperation: primary.operation == .add ? nil : primary.operation,
      primaryEnabled: compound && !primary.enabled ? false : nil,
      additionalComponents: components.count > 1 ? Array(components.dropFirst()) : nil,
      luminance: primary.luminance, colorRange: primary.colorRange, brush: primary.brush, automatic: primary.automatic)
    for key in keys {
      if let scalar = value(adjustmentField(key), in: correction).flatMap(Float.init) {
        mask[key] = scalar * (key == .exposure ? 4 : 100)
      }
    }
    // Preserve unsupported Adobe corrections for a later round trip.
    guard (try? mask.validate()) != nil else { return nil }
    return mask
  }

  private static func readComponent(_ part: XMLElement, includingDetectorRecipes: Bool) -> RawMaskComponent? {
    let mode = value("MaskBlendMode", in: part) ?? "0"
    let valueField = value("MaskValue", in: part) ?? (mode == "1" ? "0" : "1")
    guard let maskValue = Double(valueField), mode == "0" || mode == "1",
      maskValue == 1 || (mode == "1" && maskValue == 0),
      let partID = identifier(value("MaskSyncID", in: part)) else { return nil }
    func number(_ key: String) -> Double? { value(key, in: part).flatMap(Double.init) }
    let corners: (PathPoint, PathPoint)
    let radial: RawRadialGradient?
    var luminance: RawLuminanceRange?
    var colorRange: RawColorRange?
    var brush: RawBrushMask?
    var automatic: RawAutomaticMask?
    let inverted: Bool
    switch value("What", in: part) {
    case "Mask/Gradient":
      guard let fx = number("FullX"), let fy = number("FullY"),
        let zx = number("ZeroX"), let zy = number("ZeroY") else { return nil }
      corners = (PathPoint(fx, fy), PathPoint(zx, zy))
      radial = nil
      inverted = flag("MaskInverted", in: part, default: false)
    case "Mask/CircularGradient":
      guard number("Version") == 2, number("Midpoint") == 50, number("Roundness") == 0,
        let left = number("Left"), let top = number("Top"), let right = number("Right"), let bottom = number("Bottom"),
        let angle = number("Angle"), let feather = number("Feather") else { return nil }
      let flipped = flag("Flipped", in: part, default: true)
      inverted = flag("MaskInverted", in: part, default: !flipped)
      guard flipped != inverted else { return nil }
      corners = (PathPoint(left, top), PathPoint(right, bottom))
      radial = RawRadialGradient(angleDegrees: angle, feather: feather)
    case "Mask/RangeMask":
      guard let property = elements(part, named: "CorrectionRangeMask", uri: crs).first else { return nil }
      let range = structure(property)
      guard value("Version", in: range) == "3" else { return nil }
      switch value("Type", in: range) {
      case "1": colorRange = readColorRange(range)
      case "2": luminance = readLuminanceRange(range)
      default: return nil
      }
      guard luminance != nil || colorRange != nil else { return nil }
      inverted = flag("MaskInverted", in: part, default: flag("Invert", in: range, default: false))
      if value("Invert", in: range) != nil, flag("Invert", in: range, default: false) != inverted { return nil }
      corners = (PathPoint(0, 0), PathPoint(1, 1))
      radial = nil
    case "Mask/Aggregate":
      guard let painted = readBrush(part) else { return nil }
      brush = painted
      inverted = flag("MaskInverted", in: part, default: false)
      corners = (PathPoint(0, 0), PathPoint(1, 1))
      radial = nil
    case "Mask/Image" where includingDetectorRecipes:
      guard let recipe = readDetectorRecipe(part) else { return nil }
      automatic = recipe
      inverted = flag("MaskInverted", in: part, default: false)
      corners = (PathPoint(0, 0), PathPoint(1, 1))
      radial = nil
    default:
      return nil
    }
    let operation: RawMaskOperation = mode == "0" ? .add : (inverted ? .intersect : .subtract)
    return RawMaskComponent(id: partID,
      name: value("MaskName", in: part) ?? automatic?.componentTitle ?? (brush != nil ? "Brush" : colorRange != nil ? "Color Range" :
        luminance != nil ? "Luminance Range" : radial == nil ? "Linear Gradient" : "Radial Gradient"),
      full: corners.0, zero: corners.1, radial: radial,
      inverted: operation == .intersect ? false : inverted,
      enabled: flag("MaskActive", in: part, default: true), operation: operation, luminance: luminance,
      colorRange: colorRange, brush: brush, automatic: automatic)
  }

  private static let landscapeCategories: [String: RawLandscapeFeature] = [
    "50001": .architecture, "50002": .mountains, "50004": .naturalGround,
    "50005": .vegetation, "50006": .sky, "50007": .water, "50008": .snow,
  ]

  private static func readDetectorRecipe(_ part: XMLElement) -> RawAutomaticMask? {
    guard value("MaskVersion", in: part) == "1" else { return nil }
    let gestures = elements(part, named: "Gesture", uri: crs)
    let region: RawAutomaticMask.Region
    var feature: RawLandscapeFeature?
    var guide: RawObjectMaskGuide?
    switch (value("MaskSubType", in: part), value("MaskSubCategoryID", in: part)) {
    case ("1", nil) where gestures.isEmpty: region = .subject
    case ("2", nil) where gestures.isEmpty: region = .sky
    case ("0", "22") where gestures.isEmpty: region = .background
    case ("0", let category?) where gestures.isEmpty:
      guard let landscape = landscapeCategories[category] else { return nil }
      region = .landscape
      feature = landscape
    case ("0", nil) where gestures.count == 1:
      guard let rectangle = readObjectRectangle(gestures[0]) else { return nil }
      region = .object
      guide = rectangle
    default: return nil
    }
    return try? RawAutomaticMask(region: region, coverage: .empty(width: 1, height: 1),
      objectGuide: guide, landscapeFeatures: feature.map { [$0] }, unavailableCoverage: true)
  }

  private static func readObjectRectangle(_ gesture: XMLElement) -> RawObjectMaskGuide? {
    guard let list = elements(gesture, named: "Seq", uri: rdf).first else { return nil }
    let entries = elements(list, named: "li", uri: rdf)
    guard entries.count == 1 else { return nil }
    let polygon = structure(entries[0])
    guard value("What", in: polygon) == "Mask/Polygon",
      flag("MaskActive", in: polygon, default: true), !flag("MaskInverted", in: polygon, default: false),
      (value("MaskBlendMode", in: polygon) ?? "0") == "0", (value("MaskValue", in: polygon) ?? "1") == "1",
      let points = elements(polygon, named: "Points", uri: crs).first,
      let sequence = elements(points, named: "Seq", uri: rdf).first else { return nil }
    let vertices = elements(sequence, named: "li", uri: rdf)
    guard vertices.count == 4 else { return nil }
    let corners = vertices.compactMap { element -> PathPoint? in
      let point = structure(element)
      guard let x = value("X", in: point).flatMap(Double.init),
        let y = value("Y", in: point).flatMap(Double.init) else { return nil }
      return PathPoint(x, y)
    }
    guard corners.count == 4,
      corners[0].x == corners[2].x, corners[1].x == corners[3].x,
      corners[0].y == corners[1].y, corners[2].y == corners[3].y else { return nil }
    // Adobe stores rows of corners. The object guide expects perimeter order.
    return try? RawObjectMaskGuide(kind: .rectangle, points: [corners[0], corners[1], corners[3], corners[2]])
  }

  private static func readBrush(_ aggregate: XMLElement) -> RawBrushMask? {
    guard let property = elements(aggregate, named: "Masks", uri: crs).first,
      let sequence = elements(property, named: "Seq", uri: rdf).first else { return nil }
    let entries = elements(sequence, named: "li", uri: rdf)
    guard (1...RawBrushMask.maximumStrokes).contains(entries.count) else { return nil }
    var strokes: [RawBrushMask.Stroke] = []
    for entry in entries {
      guard let stroke = readStroke(structure(entry)) else { return nil }
      strokes.append(stroke)
    }
    return try? RawBrushMask(strokes: strokes)
  }

  private static func readStroke(_ node: XMLElement) -> RawBrushMask.Stroke? {
    let supported = Set(["What", "MaskActive", "MaskBlendMode", "MaskInverted", "MaskSyncID",
      "MaskValue", "Radius", "Flow", "CenterWeight", "Dabs"])
    guard ((node.attributes ?? []) + (node.children ?? [])).allSatisfy({
      $0.uri != crs || $0.localName.map(supported.contains) == true
    }), value("What", in: node) == "Mask/Paint", (value("MaskBlendMode", in: node) ?? "0") == "0",
      !flag("MaskInverted", in: node, default: false),
      let id = identifier(value("MaskSyncID", in: node)),
      let radius = value("Radius", in: node).flatMap(Double.init),
      let density = value("MaskValue", in: node).flatMap(Double.init),
      let flow = value("Flow", in: node).flatMap(Double.init),
      let center = value("CenterWeight", in: node).flatMap(Double.init),
      let property = elements(node, named: "Dabs", uri: crs).first,
      let sequence = elements(property, named: "Seq", uri: rdf).first else { return nil }
    let commands = elements(sequence, named: "li", uri: rdf)
    guard commands.count <= RawBrushMask.maximumDabsPerStroke + 2 else { return nil }
    var dabs: [RawBrushMask.Dab] = []
    var headers: Set<Substring> = []
    for command in commands {
      guard let terms = command.stringValue?.split(whereSeparator: \.isWhitespace),
        let type = terms.first else { return nil }
      if type == "f" || type == "h" {
        guard dabs.isEmpty, headers.insert(type).inserted, terms.count == 2,
          let number = Double(terms[1]), abs(number - (type == "f" ? flow : center)) <= 0.000_051 else {
          return nil
        }
        continue
      }
      guard type == "d" || type == "M", terms.count == 3,
        let x = Double(terms[1]), let y = Double(terms[2]) else { return nil }
      dabs.append(.init(point: PathPoint(x, y), samplesColor: type == "M"))
    }
    return try? RawBrushMask.Stroke(id: id, enabled: flag("MaskActive", in: node, default: true),
      radius: radius, centerWeight: center, flow: flow, density: density, dabs: dabs)
  }

  private static func readLuminanceRange(_ range: XMLElement) -> RawLuminanceRange? {
    guard let handles = value("LumRange", in: range)?.split(whereSeparator: \.isWhitespace), handles.count == 4,
      let a = Float(handles[0]), let b = Float(handles[1]), let c = Float(handles[2]), let d = Float(handles[3])
    else { return nil }
    let samplePayload = value("LuminanceDepthSampleInfo", in: range)
    let sampleType = value("SampleType", in: range) ?? (samplePayload == nil ? "0" : "1")
    let points: [PathPoint]?
    switch sampleType {
    case "0": points = nil
    case "1":
      guard let parts = samplePayload?.split(whereSeparator: \.isWhitespace),
        parts.first == "1", [3, 11].contains(parts.count) else { return nil }
      let scalars = parts.dropFirst().compactMap { Double($0) }
      guard scalars.count == parts.count - 1 else { return nil }
      points = stride(from: 0, to: scalars.count, by: 2).map { PathPoint(scalars[$0], scalars[$0 + 1]) }
    default: return nil
    }
    return try? RawLuminanceRange(lowerFeather: a, lowerFull: b, upperFull: c, upperFeather: d, samplePoints: points)
  }

  private static func readColorRange(_ range: XMLElement) -> RawColorRange? {
    guard let refine = value("ColorAmount", in: range).flatMap(Double.init) else { return nil }
    func list(_ name: String, in node: XMLElement) -> [XMLElement]? {
      guard let property = elements(node, named: name, uri: crs).first,
        let sequence = elements(property, named: "Seq", uri: rdf).first else { return nil }
      return elements(sequence, named: "li", uri: rdf)
    }
    func numbers(_ text: String?, count: Int) -> [Double]? {
      guard let text else { return nil }
      let terms = text.split(whereSeparator: \.isWhitespace)
      guard terms.count == count else { return nil }
      let scalars = terms.compactMap { Double($0) }
      return scalars.count == count && scalars.allSatisfy(\.isFinite) ? scalars : nil
    }
    var ordered: [(index: Int, sample: RawColorRange.Sample)] = []
    switch value("SampleType", in: range) {
    case "0":
      guard let points = list("PointModels", in: range), list("AreaModels", in: range) == nil,
        (1...RawColorRange.maximumSamples).contains(points.count) else { return nil }
      for item in points {
        guard let row = numbers(item.stringValue, count: 6),
          let index = Int(exactly: row[5]), (0..<RawColorRange.maximumSamples).contains(index),
          let sample = try? RawColorRange.Sample(points: [PathPoint(row[3], row[4])],
            interchangeModel: [Array(row[0..<3])]) else { return nil }
        ordered.append((index, sample))
      }
    case "1":
      guard let areas = list("AreaModels", in: range), list("PointModels", in: range) == nil,
        (1...RawColorRange.maximumSamples).contains(areas.count) else { return nil }
      for item in areas {
        let area = structure(item)
        guard let row = numbers(value("ColorRangeMaskAreaSampleInfo", in: area), count: 11),
          let index = Int(exactly: row[10]), (0..<RawColorRange.maximumSamples).contains(index),
          let components = list("AreaComponents", in: area), (1...64).contains(components.count) else { return nil }
        let points = stride(from: 0, to: 10, by: 2).map { PathPoint(row[$0], row[$0 + 1]) }
        let models = components.compactMap { numbers($0.stringValue, count: 4) }
        guard models.count == components.count,
          let sample = try? RawColorRange.Sample(points: points, interchangeModel: models) else { return nil }
        ordered.append((index, sample))
      }
    default: return nil
    }
    guard Set(ordered.map(\.index)).count == ordered.count else { return nil }
    return try? RawColorRange(refine: refine, samples: ordered.sorted { $0.index < $1.index }.map(\.sample))
  }

  static func canWrite(_ mask: RawLocalMask, includingDetectorRecipes: Bool = false) -> Bool {
    guard mask.emptyGroup != true,
      mask.orderedComponents.compactMap(\.automatic).allSatisfy({
        includingDetectorRecipes && detectorRecord($0) != nil
      }) else { return false }
    return mask.orderedComponents.compactMap(\.colorRange).allSatisfy { range in
      let arity = range.samples.first?.points.count
      return range.samples.allSatisfy { $0.points.count == arity && $0.interchangeModel != nil }
    }
  }

  private static func flag(_ key: String, in item: XMLElement, default fallback: Bool) -> Bool {
    guard let text = value(key, in: item)?.lowercased() else { return fallback }
    return text == "true" || text == "1"
  }

  private static func write(_ mask: RawLinearMask, into item: XMLElement) {
    let correction: XMLElement
    if item.children?.isEmpty != false && item.attributes?.isEmpty != false {
      correction = XMLElement(name: "rdf:Description", uri: rdf)
      item.addChild(correction)
    } else {
      correction = structure(item)
    }
    let key = { (id: UUID) in id.uuidString.replacingOccurrences(of: "-", with: "") }
    var fields = ["What": "Correction", "CorrectionAmount": String(mask.amount),
      "CorrectionActive": String(mask.enabled), "CorrectionName": mask.name, "CorrectionSyncID": key(mask.id)]
    for control in RawLinearMask.Adjustment.allCases {
      fields[adjustmentField(control)] = String(mask[control] / (control == .exposure ? 4 : 100))
    }
    write(fields, in: correction)
    let maskProperty = elements(correction, named: "CorrectionMasks", uri: crs).first
      ?? XMLElement(name: "crs:CorrectionMasks", uri: crs)
    if maskProperty.parent == nil { correction.addChild(maskProperty) }
    let sequence = elements(maskProperty, named: "Seq", uri: rdf).first ?? XMLElement(name: "rdf:Seq", uri: rdf)
    if sequence.parent == nil { maskProperty.addChild(sequence) }
    var prior: [UUID: XMLElement] = [:]
    for element in elements(sequence, named: "li", uri: rdf) {
      if let id = identifier(value("MaskSyncID", in: structure(element))) { prior[id] = element }
      element.detach()
    }
    for shape in mask.orderedComponents {
      let gradient = prior[shape.id] ?? XMLElement(name: "rdf:li", uri: rdf)
      sequence.addChild(gradient)
      if shape.brush != nil || shape.automatic != nil,
        gradient.children?.isEmpty != false, gradient.attributes?.isEmpty != false {
        gradient.addChild(XMLElement(name: "rdf:Description", uri: rdf))
      }
      write(shape, into: structure(gradient))
    }
  }

  private static func write(_ fields: [String: String], in node: XMLElement) {
    if node.localName == "li", node.uri == rdf,
      node.attributes?.contains(where: { $0.localName == "parseType" && $0.uri == rdf }) != true {
      node.addAttribute(XMLNode.attribute(withName: "rdf:parseType", uri: rdf, stringValue: "Resource") as! XMLNode)
    }
    for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
      node.attributes?.first { $0.localName == name && $0.uri == crs }?.detach()
      for child in elements(node, named: name, uri: crs) { child.detach() }
      let property = XMLElement(name: "crs:\(name)", uri: crs)
      property.stringValue = value
      node.addChild(property)
    }
  }

  private static func write(_ shape: RawMaskComponent, into component: XMLElement) {
    let inverted = shape.operation == .intersect ? !shape.inverted : shape.inverted
    var geometry: [String: String]
    let linearFields = ["FullX", "FullY", "ZeroX", "ZeroY"]
    let radialFields = ["Top", "Left", "Bottom", "Right", "Angle", "Midpoint", "Roundness", "Feather", "Flipped", "Version"]
    let discarded: [String]
    if let automatic = shape.automatic, let record = detectorRecord(automatic) {
      discarded = linearFields + radialFields + ["CorrectionRangeMask", "Masks", "MaskSubCategoryID"]
      geometry = record.fields
      for property in elements(component, named: "Gesture", uri: crs) { property.detach() }
      if let corners = record.corners { writeRectangle(corners, for: shape.id, into: component) }
    } else if let brush = shape.brush {
      discarded = linearFields + radialFields + ["CorrectionRangeMask"]
      geometry = ["What": "Mask/Aggregate"]
      write(brush, into: component)
    } else if let range = shape.colorRange {
      discarded = linearFields + radialFields + ["Masks"]
      geometry = ["What": "Mask/RangeMask"]
      write(range, inverted: inverted, into: component)
    } else if let range = shape.luminance {
      discarded = linearFields + radialFields + ["Masks"]
      geometry = ["What": "Mask/RangeMask"]
      write(range, inverted: inverted, into: component)
    } else if let radial = shape.radial {
      discarded = linearFields + ["CorrectionRangeMask", "Masks"]
      geometry = ["What": "Mask/CircularGradient", "Top": String(shape.full.y), "Left": String(shape.full.x),
        "Bottom": String(shape.zero.y), "Right": String(shape.zero.x), "Angle": String(radial.angleDegrees),
        "Midpoint": "50", "Roundness": "0", "Feather": String(radial.feather),
        "Flipped": String(!inverted), "Version": "2"]
    } else {
      discarded = radialFields + ["CorrectionRangeMask", "Masks"]
      geometry = ["What": "Mask/Gradient", "FullX": String(shape.full.x), "FullY": String(shape.full.y),
        "ZeroX": String(shape.zero.x), "ZeroY": String(shape.zero.y)]
    }
    for field in discarded {
      component.attributes?.first { $0.localName == field && $0.uri == crs }?.detach()
      for element in elements(component, named: field, uri: crs) { element.detach() }
    }
    geometry["MaskActive"] = String(shape.enabled)
    geometry["MaskName"] = shape.name
    geometry["MaskBlendMode"] = shape.operation == .add ? "0" : "1"
    geometry["MaskInverted"] = String(inverted)
    geometry["MaskSyncID"] = shape.id.uuidString.replacingOccurrences(of: "-", with: "")
    geometry["MaskValue"] = shape.operation == .add ? "1" : "0"
    write(geometry, in: component)
  }

  private static func detectorRecord(_ mask: RawAutomaticMask)
    -> (fields: [String: String], corners: [PathPoint]?)? {
    guard mask.orientation == .up else { return nil }
    var fields = ["What": "Mask/Image", "MaskVersion": "1", "MaskSubType": "0",
      "ReferencePoint": "0.500000 0.500000", "ErrorReason": "0"]
    var corners: [PathPoint]?
    switch mask.region {
    case .subject: fields["MaskSubType"] = "1"
    case .sky: fields["MaskSubType"] = "2"
    case .background: fields["MaskSubCategoryID"] = "22"
    case .landscape:
      guard let features = mask.landscapeFeatures, features.count == 1,
        let category = landscapeCategories.first(where: { $0.value == features[0] })?.key else { return nil }
      fields["MaskSubCategoryID"] = category
    case .object:
      guard let guide = mask.objectGuide, guide.kind == .rectangle else { return nil }
      let sorted = guide.points.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
      guard sorted.count == 4, sorted[0].y == sorted[1].y, sorted[2].y == sorted[3].y,
        sorted[0].x == sorted[2].x, sorted[1].x == sorted[3].x else { return nil }
      corners = sorted
    case .people: return nil
    }
    return (fields, corners)
  }

  private static func writeRectangle(_ corners: [PathPoint], for componentID: UUID, into node: XMLElement) {
    let gesture = XMLElement(name: "crs:Gesture", uri: crs)
    let shapes = XMLElement(name: "rdf:Seq", uri: rdf)
    let entry = XMLElement(name: "rdf:li", uri: rdf)
    let rectangle = XMLElement(name: "rdf:Description", uri: rdf)
    var bytes = componentID.uuid
    bytes.0 ^= 0xA5
    bytes.1 ^= 0x3C
    let gestureID = UUID(uuid: bytes).uuidString.replacingOccurrences(of: "-", with: "")
    write(["What": "Mask/Polygon", "MaskActive": "true", "MaskBlendMode": "0", "MaskInverted": "false",
      "MaskSyncID": gestureID, "MaskValue": "1"], in: rectangle)
    let points = XMLElement(name: "crs:Points", uri: crs)
    let vertices = XMLElement(name: "rdf:Seq", uri: rdf)
    for point in corners {
      let vertex = XMLElement(name: "rdf:li", uri: rdf)
      vertex.addAttribute(XMLNode.attribute(withName: "crs:X", uri: crs, stringValue: String(point.x)) as! XMLNode)
      vertex.addAttribute(XMLNode.attribute(withName: "crs:Y", uri: crs, stringValue: String(point.y)) as! XMLNode)
      vertices.addChild(vertex)
    }
    points.addChild(vertices)
    rectangle.addChild(points)
    entry.addChild(rectangle)
    shapes.addChild(entry)
    gesture.addChild(shapes)
    node.addChild(gesture)
  }

  private static func write(_ brush: RawBrushMask, into component: XMLElement) {
    for property in elements(component, named: "Masks", uri: crs) { property.detach() }
    let property = XMLElement(name: "crs:Masks", uri: crs)
    let sequence = XMLElement(name: "rdf:Seq", uri: rdf)
    property.addChild(sequence)
    component.addChild(property)
    for stroke in brush.strokes {
      let entry = XMLElement(name: "rdf:li", uri: rdf)
      let node = XMLElement(name: "rdf:Description", uri: rdf)
      entry.addChild(node)
      sequence.addChild(entry)
      let fields = ["What": "Mask/Paint", "MaskActive": String(stroke.enabled),
        "MaskBlendMode": "0", "MaskInverted": "false", "MaskValue": String(stroke.density),
        "MaskSyncID": stroke.id.uuidString.replacingOccurrences(of: "-", with: ""),
        "Radius": String(stroke.radius), "Flow": String(stroke.flow), "CenterWeight": String(stroke.centerWeight)]
      for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
        node.addAttribute(XMLNode.attribute(withName: "crs:\(name)", uri: crs, stringValue: value) as! XMLNode)
      }
      let list = XMLElement(name: "crs:Dabs", uri: crs)
      let dabs = XMLElement(name: "rdf:Seq", uri: rdf)
      list.addChild(dabs)
      node.addChild(list)
      func append(_ text: String) {
        let item = XMLElement(name: "rdf:li", uri: rdf)
        item.stringValue = text
        dabs.addChild(item)
      }
      let locale = Locale(identifier: "en_US_POSIX")
      if stroke.flow != 1 { append(String(format: "f %.4f", locale: locale, stroke.flow)) }
      if stroke.centerWeight != 0, stroke.centerWeight != 1 {
        append(String(format: "h %.4f", locale: locale, stroke.centerWeight))
      }
      for dab in stroke.dabs {
        let code = dab.samplesColor ? "M" : "d"
        append("\(code) \(dab.point.x) \(dab.point.y)")
      }
    }
  }

  private static func rangeNode(in component: XMLElement) -> XMLElement {
    let property = elements(component, named: "CorrectionRangeMask", uri: crs).first
      ?? XMLElement(name: "crs:CorrectionRangeMask", uri: crs)
    if property.parent == nil { component.addChild(property) }
    if let description = elements(property, named: "Description", uri: rdf).first { return description }
    // ImageIO may serialize the existing RangeMask as a parseType resource. A
    // nested description can carry both scalar attributes and model sequences.
    let description = XMLElement(name: "rdf:Description", uri: rdf)
    let attributes = property.attributes ?? []
    for attribute in attributes {
      attribute.detach()
      if attribute.uri == rdf, attribute.localName == "parseType" { continue }
      description.addAttribute(attribute)
    }
    for child in property.children ?? [] {
      child.detach()
      description.addChild(child)
    }
    property.addChild(description)
    return description
  }

  private static func write(_ range: RawColorRange, inverted: Bool, into component: XMLElement) {
    let node = rangeNode(in: component)
    let points = range.samples.first?.points.count == 1
    writeRangeFields(["Type": "1", "Version": "3", "ColorAmount": String(range.refine),
      "Invert": String(inverted), "SampleType": points ? "0" : "1"], in: node)
    let sequence = XMLElement(name: "rdf:Seq", uri: rdf)
    let property = XMLElement(name: points ? "crs:PointModels" : "crs:AreaModels", uri: crs)
    property.addChild(sequence)
    node.addChild(property)
    for (index, sample) in range.samples.enumerated() {
      guard let model = sample.interchangeModel, let first = model.first else { continue }
      let item = XMLElement(name: "rdf:li", uri: rdf)
      let positions = sample.points.flatMap { [$0.x, $0.y] }
      if points {
        item.stringValue = terms(first + positions, index: index)
      } else {
        let description = XMLElement(name: "rdf:Description", uri: rdf)
        description.addAttribute(XMLNode.attribute(withName: "crs:ColorRangeMaskAreaSampleInfo", uri: crs,
          stringValue: terms(positions, index: index)) as! XMLNode)
        let components = XMLElement(name: "crs:AreaComponents", uri: crs)
        let rows = XMLElement(name: "rdf:Seq", uri: rdf)
        description.addChild(components)
        components.addChild(rows)
        for coefficients in model {
          let row = XMLElement(name: "rdf:li", uri: rdf)
          row.stringValue = terms(coefficients)
          rows.addChild(row)
        }
        item.addChild(description)
      }
      sequence.addChild(item)
    }
  }

  private static func terms(_ values: [Double], index: Int? = nil) -> String {
    var strings = values.map { String($0) }
    if let index { strings.append(String(index)) }
    return strings.joined(separator: " ")
  }

  private static func write(_ range: RawLuminanceRange, inverted: Bool, into component: XMLElement) {
    let node = rangeNode(in: component)
    let handles = [range.lowerFeather, range.lowerFull, range.upperFull, range.upperFeather]
    var fields = ["Version": "3", "Type": "2", "Invert": String(inverted),
      "SampleType": range.samplePoints == nil ? "0" : "1", "LumRange": handles.map { String($0) }.joined(separator: " ")]
    if let points = range.samplePoints {
      fields["LuminanceDepthSampleInfo"] = (["1"] + points.flatMap { [String($0.x), String($0.y)] }).joined(separator: " ")
    }
    writeRangeFields(fields, in: node)
  }

  private static func writeRangeFields(_ fields: [String: String], in node: XMLElement) {
    let knownFields: Set<String> = ["Type", "Version", "Invert", "SampleType", "LumRange",
      "LuminanceDepthSampleInfo", "ColorAmount", "PointModels", "AreaModels"]
    let retained = (node.attributes ?? []).filter { attribute in
      attribute.uri != crs || !knownFields.contains(attribute.localName ?? "")
    }
    for name in knownFields {
      for child in elements(node, named: name, uri: crs) { child.detach() }
    }
    // Foundation may replace SampleType when a namespaced Type attribute is inserted after it.
    let fieldOrder = ["Type"] + fields.keys.filter { $0 != "Type" }.sorted()
    let attributes = fieldOrder.compactMap { name in
      fields[name].map { XMLNode.attribute(withName: "crs:\(name)", uri: crs, stringValue: $0) as! XMLNode }
    }
    node.attributes = retained + attributes
  }
}
