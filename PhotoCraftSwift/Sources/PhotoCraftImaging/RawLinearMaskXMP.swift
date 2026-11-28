import Foundation
import PhotoCraftCore

/// Interchange for Adobe's MaskGroupBasedCorrections with one linear component.
enum RawLinearMaskXMP {
  private static let crs = "http://ns.adobe.com/camera-raw-settings/1.0/"
  private static let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  static let field = "MaskGroupBasedCorrections"

  private static func adjustmentField(_ key: RawLinearMask.Adjustment) -> String {
    switch key {
    case .exposure, .contrast, .highlights, .shadows, .whites, .blacks:
      "Local\(key.title)2012"
    case .temperature, .tint, .saturation:
      "Local\(key.title)"
    }
  }

  static func read(_ data: Data) throws -> [RawLinearMask]? {
    let document = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
    guard let list = try groupList(in: document) else { return nil }
    return try elements(list, named: "li", uri: rdf).compactMap(readCorrection)
  }

  /// Keep unrepresented correction records from the input packet in place.
  static func write(_ masks: [RawLinearMask], into packet: Data) throws -> Data {
    let document = try XMLDocument(data: packet, options: [.nodeLoadExternalEntitiesNever])
    let group: XMLElement
    if let existing = try groupList(in: document) {
      group = existing
    } else {
      guard !masks.isEmpty else { return packet }
      guard let description = try document.nodes(forXPath:
        "//*[local-name()='RDF']/*[local-name()='Description']")
        .compactMap({ $0 as? XMLElement }).first(where: { $0.uri == rdf && $0.parent?.uri == rdf }) else {
        throw CraftError.invalid("The XMP packet has no Camera Raw description.")
      }
      let property = XMLElement(name: "crs:\(field)", uri: crs)
      property.addNamespace(XMLNode.namespace(withName: "crs", stringValue: crs) as! XMLNode)
      group = XMLElement(name: "rdf:Seq", uri: rdf)
      property.addChild(group)
      description.addChild(property)
    }
    let prior = try elements(group, named: "li", uri: rdf).compactMap { element -> (XMLElement, RawLinearMask)? in
      try readCorrection(element).map { (element, $0) }
    }
    if prior.map(\.1) == masks { return packet }
    var remaining = Dictionary(uniqueKeysWithValues: masks.map { ($0.id, $0) })
    for (element, original) in prior {
      guard let replacement = remaining.removeValue(forKey: original.id) else {
        element.detach()
        continue
      }
      if replacement != original {
        write(replacement, into: element)
      }
    }
    for mask in masks where remaining[mask.id] != nil {
      let item = XMLElement(name: "rdf:li", uri: rdf)
      write(mask, into: item)
      group.addChild(item)
    }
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

  private static func readCorrection(_ item: XMLElement) throws -> RawLinearMask? {
    let correction = structure(item)
    let keys = RawLinearMask.Adjustment.allCases
    guard value("What", in: correction) == "Correction",
      !hasUnsupportedAdjustments(correction, supported: Set(keys.map(adjustmentField))),
      let id = identifier(value("CorrectionSyncID", in: correction)),
      let property = elements(correction, named: "CorrectionMasks", uri: crs).first,
      let list = elements(property, named: "Seq", uri: rdf).first else { return nil }
    let parts = elements(list, named: "li", uri: rdf)
    guard parts.count == 1, let element = parts.first else { return nil }
    let part = structure(element)
    guard value("What", in: part) == "Mask/Gradient", (value("MaskBlendMode", in: part) ?? "0") == "0",
      (value("MaskValue", in: part).flatMap(Double.init) ?? 1) == 1,
      let partID = identifier(value("MaskSyncID", in: part)),
      let fx = value("FullX", in: part).flatMap(Double.init), let fy = value("FullY", in: part).flatMap(Double.init),
      let zx = value("ZeroX", in: part).flatMap(Double.init), let zy = value("ZeroY", in: part).flatMap(Double.init) else { return nil }
    let name = value("CorrectionName", in: correction) ?? "Mask"
    let gradientName = value("MaskName", in: part) ?? "Linear Gradient"
    let amount = value("CorrectionAmount", in: correction).flatMap(Float.init) ?? 1
    var mask = RawLinearMask(id: id, gradientID: partID, name: name, gradientName: gradientName,
      full: PathPoint(fx, fy), zero: PathPoint(zx, zy), inverted: flag("MaskInverted", in: part, default: false),
      enabled: flag("CorrectionActive", in: correction, default: true) && flag("MaskActive", in: part, default: true),
      amount: amount)
    for key in keys {
      if let scalar = value(adjustmentField(key), in: correction).flatMap(Float.init) {
        mask[key] = scalar * (key == .exposure ? 4 : 100)
      }
    }
    // Preserve Adobe corrections outside the currently editable range.
    guard (try? mask.validate()) != nil else { return nil }
    return mask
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
    func write(_ fields: [String: String], in node: XMLElement) {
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
    let gradient = elements(sequence, named: "li", uri: rdf).first ?? XMLElement(name: "rdf:li", uri: rdf)
    if gradient.parent == nil { sequence.addChild(gradient) }
    write(["What": "Mask/Gradient", "MaskActive": "true", "MaskName": mask.gradientName,
      "MaskBlendMode": "0", "MaskInverted": String(mask.inverted), "MaskSyncID": key(mask.gradientID),
      "MaskValue": "1", "FullX": String(mask.full.x), "FullY": String(mask.full.y),
      "ZeroX": String(mask.zero.x), "ZeroY": String(mask.zero.y)], in: structure(gradient))
  }
}
