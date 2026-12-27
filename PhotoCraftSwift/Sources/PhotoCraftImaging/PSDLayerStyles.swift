import Foundation
import PhotoCraftCore

/// Native descriptor mapping derived from PhotoCraft io/effects_map.rs (MIT OR Apache-2.0).
/// Only represented effects/options are accepted; rich styles remain editable in native archives.
enum PSDLayerStyles {
  static let kinds: [(String, String, LayerEffect.Kind)] = [
    ("DrSh", "dropShadowMulti", .dropShadow), ("IrSh", "innerShadowMulti", .innerShadow),
    ("OrGl", "", .outerGlow), ("IrGl", "", .innerGlow),
    ("SoFi", "solidFillMulti", .colorOverlay), ("GrFl", "gradientFillMulti", .gradientOverlay),
    ("patternFill", "", .patternOverlay),
    ("FrFX", "frameFXMulti", .stroke),
  ]
  static let blends = ["Nrml", "Dslv", "Drkn", "Mltp", "CBrn", "linearBurn", "darkerColor", "Lghn", "Scrn", "CDdg", "linearDodge", "lighterColor", "Ovrl", "SftL", "HrdL", "vividLight", "linearLight", "pinLight", "hardMix", "Dfrn", "Xclu", "blendSubtraction", "blendDivide", "H   ", "Strt", "Clr ", "Lmns"]
  static func unit(_ value: Double, _ code: String) -> PSDValue { .unit(Data(code.utf8), value.bitPattern) }
  static func enumValue(_ type: String, _ value: String) -> PSDValue { .enumerated(PSDID(type), PSDID(value)) }
  static func color(_ p: Pixel) throws -> PSDValue {
    let d = try PSDDescriptor.read(PSDSolidColor.write(p)); return d["Clr "]!
  }
  static func contour(_ value: EffectContour = EffectContour()) -> PSDValue {
    let points = value.points.isEmpty ? [[Float(0), 0], [1, 1]] : value.points
    let curve = points.enumerated().map { index, point in
      PSDValue.object(PSDDescriptor("CrPt", items: [
        .init("Hrzn", .number(Double(point[0]) * 255)), .init("Vrtc", .number(Double(point[1]) * 255)),
        .init("Cnty", .boolean(value.smoothPoints?[index] ?? !value.points.isEmpty)),
      ]))
    }
    return .object(PSDDescriptor("ShpC", items: [
      .init("Nm  ", .text(Array(value.name.utf16))), .init("Crv ", .list(curve)),
    ]))
  }

  private static func readDropShadowContour(_ raw: PSDValue?) throws -> EffectContour {
    guard let raw else { return EffectContour() }
    guard case .object(let shape) = raw, shape.classID.text == "ShpC",
          case .list(let curve) = shape["Crv "], (2...256).contains(curve.count) else {
      throw CraftError.unsupported("Unrepresented Photoshop Drop Shadow contour.")
    }
    try PSDGradient.supported(shape, keys: ["Nm  ", "Crv "])
    let name: String
    if case .text(let title) = shape["Nm  "] {
      let units = title.last == 0 ? title.dropLast() : title[...]
      name = String(decoding: units, as: UTF16.self)
    }
    else if shape["Nm  "] == nil { name = "Linear" }
    else { throw CraftError.invalid("Invalid Photoshop Drop Shadow contour name.") }
    var coordinates = [[Float]]()
    var smooth = [Bool]()
    for value in curve {
      guard case .object(let point) = value, point.classID.text == "CrPt",
            let horizontal = point["Hrzn"]?.number, (0...255).contains(horizontal),
            let vertical = point["Vrtc"]?.number, (0...255).contains(vertical) else {
        throw CraftError.invalid("Invalid Photoshop Drop Shadow contour point.")
      }
      try PSDGradient.supported(point, keys: ["Hrzn", "Vrtc", "Cnty"])
      var continuous = false
      if let raw = point["Cnty"] {
        guard case .boolean(let value) = raw else { throw CraftError.invalid("Invalid contour point continuity.") }
        continuous = value
      }
      coordinates.append([Float(horizontal / 255), Float(vertical / 255)])
      smooth.append(continuous)
    }
    if name == "Linear", coordinates == [[0, 0], [1, 1]], !smooth.contains(true) { return EffectContour() }
    return EffectContour(name: name, points: coordinates, smoothPoints: smooth.contains(false) ? smooth : nil)
  }

  private static func representsAdvancedControls(_ effect: LayerEffect) -> Bool {
    guard let value = effect.advanced else { return true }
    guard effect.kind == .dropShadow, value != LayerEffectAdvanced(), effect.distance >= 0,
          value.contour.points.count >= 2
            || (value.contour.points.isEmpty && value.contour.name == "Linear") else { return false }
    var supported = LayerEffectAdvanced()
    supported.contour = value.contour
    supported.antiAlias = value.antiAlias
    supported.noise = value.noise
    supported.knocksOut = value.knocksOut
    return value == supported
  }
  private static let legacyShadowEnabledOffset = 38

  /// The older record is a compatibility projection when an object-based
  /// descriptor is present. Photoshop uses it directly for legacy-only files.
  static func readLayerTags(_ tags: [String: Data], globalAngle: Double, globalAltitude: Double) throws -> LayerStyle? {
    let single = try tags["lfx2"].map { try read($0, globalAngle: globalAngle, globalAltitude: globalAltitude) }
    let multiple = try tags["lmfx"].map { try read($0, globalAngle: globalAngle, globalAltitude: globalAltitude) }
    if let modern = multiple ?? single { return modern }
    let legacy = tags["lrFX"]
    let shadow = try legacy.flatMap(activeLegacyDropShadow)
    guard let legacy, let shadow else { return nil }
    let effect = try readLegacyDropShadow(Data(legacy[shadow]))
    var style = LayerStyle(effects: [effect])
    style.lightAngle = globalAngle
    style.lightAltitude = globalAltitude
    try style.validate()
    return style
  }

  private static func activeLegacyDropShadow(_ data: Data) throws -> Range<Int>? {
    var reader = PSDReader(data: data)
    guard try reader.u16() == 0 else { throw CraftError.unsupported("Unknown legacy Photoshop layer effects version.") }
    let count = try reader.u16()
    guard (6...7).contains(count) else { throw CraftError.invalid("Invalid legacy layer effect count.") }
    let layouts: [String: (sizes: Set<Int>, enabledOffset: Int)] = [
      "dsdw": ([41, 51], legacyShadowEnabledOffset), "isdw": ([41, 51], 38),
      "oglw": ([32, 42], 30), "iglw": ([33, 43], 30), "bevl": ([58, 78], 55), "sofi": ([34], 23),
    ]
    var keys = Set<String>()
    var shadow: Range<Int>?
    for _ in 0..<count {
      guard try reader.string(4) == "8BIM" else { throw CraftError.invalid("Invalid legacy layer effect signature.") }
      let key = try reader.string(4), size = try reader.u32()
      guard keys.insert(key).inserted else { throw CraftError.invalid("Duplicate legacy layer effect.") }
      let start = data.startIndex + reader.offset
      if key == "cmnS" {
        guard size == 7, try reader.bytes(size) == Data([0, 0, 0, 0, 1, 0, 0]) else {
          throw CraftError.unsupported("Unrepresented legacy layer effect state.")
        }
      } else {
        guard let layout = layouts[key], layout.sizes.contains(size) else {
          throw CraftError.unsupported("Unrepresented legacy Photoshop layer effect \(key).")
        }
        let bytes = try reader.bytes(size)
        let flag = bytes[layout.enabledOffset]
        guard flag <= 1 else { throw CraftError.invalid("Invalid legacy layer effect enabled flag.") }
        if flag == 1 {
          if key != "dsdw" {
            if PhotoshopCalibrationRuntime.isCalibrated { continue }
            throw CraftError.unsupported("Unrepresented active legacy Photoshop layer effect \(key).")
          }
          var record = PSDReader(data: bytes)
          let version = try record.u32()
          guard (version == 0 && size == 41) || (version == 2 && size == 51) else {
            throw CraftError.unsupported("Unknown legacy Photoshop Drop Shadow version.")
          }
          shadow = start..<(start + size)
        }
      }
    }
    guard keys.contains("cmnS"), reader.remaining <= 3, try reader.consumePadding(0) else {
      throw CraftError.invalid("Invalid legacy layer effect padding or state.")
    }
    return shadow
  }

  private static func readLegacyDropShadow(_ data: Data) throws -> LayerEffect {
    var reader = PSDReader(data: data)
    _ = try reader.u32()
    var effect = LayerEffect(.dropShadow)
    effect.size = Double(try reader.i32()) / 65_536
    _ = try reader.u32() // Photoshop opens this historical intensity field with Spread at zero.
    effect.angle = Double(try reader.i32()) / 65_536
    effect.distance = Double(try reader.i32()) / 65_536
    guard try reader.u16() == 0 else {
      throw CraftError.unsupported("Legacy Photoshop Drop Shadow requires an RGB color.")
    }
    func component() throws -> Float {
      let value = try reader.u16()
      return value == 65_535 ? 1 : Float(value) / 65_536
    }
    effect.color = try Pixel(component(), component(), component())
    _ = try reader.u16()
    guard try reader.string(4) == "8BIM",
          let mode = try PSDCodec.keys.firstIndex(of: reader.string(4)) else {
      throw CraftError.unsupported("Unrepresented legacy Photoshop Drop Shadow blend mode.")
    }
    effect.blendMode = BlendMode.allCases[mode]
    _ = try reader.u8()
    let global = try reader.u8()
    guard global <= 1 else { throw CraftError.invalid("Invalid legacy Global Light flag.") }
    effect.useGlobalLight = global == 1
    effect.opacity = legacyOpacity(try reader.u8())
    try effect.validate()
    return effect
  }

  private static func legacyOpacity(_ raw: UInt8) -> Float {
    (Float(raw) * 100 / 255).rounded() / 100
  }

  /// Refresh any active legacy shadow projection so a saved edit never leaves
  /// stale visible effects for readers that use the old record.
  static func legacyProjection(_ original: Data, for style: LayerStyle, sharedLight: GlobalLight?) throws -> Data {
    guard let record = try activeLegacyDropShadow(original) else { return original }
    let shadows = style.effects.filter { $0.kind == .dropShadow }
    var updated = original
    guard shadows.count == 1, let shadow = shadows.first, style.enabled, style.scale == 100,
          shadow.enabled, shadow.spread == 0, shadow.color.a == 1,
          legacySupportsControls(shadow) else {
      updated[record.lowerBound + legacyShadowEnabledOffset] = 0
      return updated
    }
    let angle = shadow.useGlobalLight ? (sharedLight?.angle ?? style.lightAngle) : shadow.angle
    let blend = PSDCodec.keys[BlendMode.allCases.firstIndex(of: shadow.blendMode)!]
    func fixed(_ value: Double) -> Int { Int((value * 65_536).rounded()) }
    func colorRecord(_ p: Pixel) -> Data {
      var writer = PSDWriter()
      writer.n(0, 2)
      for component in [p.r, p.g, p.b] {
        writer.n(min(65_535, fixed(Double(component))), 2)
      }
      writer.n(0, 2)
      return writer.data
    }

    var writer = PSDWriter()
    writer.data.append(original[record.lowerBound..<(record.lowerBound + 4)])
    writer.n(fixed(shadow.size), 4)
    writer.n(0, 4)
    writer.n(fixed(angle), 4)
    writer.n(fixed(shadow.distance), 4)
    let color = colorRecord(shadow.color)
    writer.data.append(color)
    writer.text("8BIM" + blend)
    writer.n(1, 1)
    writer.n(shadow.useGlobalLight ? 1 : 0, 1)
    let originalOpacity = original[record.lowerBound + 40]
    writer.n(legacyOpacity(originalOpacity) == shadow.opacity
      ? Int(originalOpacity) : Int((shadow.opacity * 255).rounded()), 1)
    if record.count == 51 { writer.data.append(color) }
    updated.replaceSubrange(record, with: writer.data)
    return updated
  }

  private static func legacySupportsControls(_ effect: LayerEffect) -> Bool {
    guard effect.distance >= 0 else { return false }
    guard let advanced = effect.advanced else { return true }
    let points = advanced.contour.points
    let linear = points.isEmpty || (points == [[0, 0], [1, 1]]
      && advanced.contour.smoothPoints?.contains(true) != true)
    return linear && !advanced.antiAlias && advanced.knocksOut && advanced.noise == 0
  }
  static func write(_ style: LayerStyle, sharedLight: GlobalLight? = nil, original: Data? = nil,
                    patterns: [RasterPattern] = []) throws -> Data {
    try style.validate()
    if PhotoshopCalibrationRuntime.isCalibrated, let preserved = style.sourcePSDData {
      return preserved
    }
    let hasPattern = style.effects.contains { $0.kind == .patternOverlay }
    guard style.sourcePSDData == nil, style.effects.allSatisfy(representsAdvancedControls),
          style.referenceOffset == nil || hasPattern else {
      throw CraftError.unsupported("Advanced effect controls/reference data require Photato until their editable PSD mapping is qualified.")
    }
    if style.effects.contains(where: { $0.kind == .gradientOverlay || $0.kind == .patternOverlay }), let original,
      var decoded = try? read(original, globalAngle: style.lightAngle, globalAltitude: style.lightAltitude) {
      decoded.fillOpacity = style.fillOpacity
      decoded.restrictedChannels = style.restrictedChannels
      decoded.referenceOffset = style.referenceOffset
      if decoded == style { return original }
    }
    var items: [PSDDescriptor.Item] = [.init("Scl ", unit(style.scale,"#Prc")), .init("masterFXSwitch", .boolean(style.enabled))]
    for (single,multi,kind) in kinds {
      let effects = style.effects.filter { $0.kind == kind }
      guard effects.count <= 10, effects.count <= 1 || !multi.isEmpty else {
        throw CraftError.unsupported("This PSD effect supports fewer instances; keep the native original.")
      }
      let values = try effects.map { effect -> PSDValue in
        var fields: [PSDDescriptor.Item] = [.init("enab", .boolean(effect.enabled)), .init("present", .boolean(true)),
          .init("showInDialog", .boolean(true)), .init("Md  ", enumValue("BlnM",blends[BlendMode.allCases.firstIndex(of: effect.blendMode)!])),
          .init("Opct", unit(Double(effect.opacity)*100,"#Prc"))]
        if kind != .gradientOverlay && kind != .patternOverlay { fields.append(.init("Clr ", try color(effect.color))) }
        if kind == .dropShadow || kind == .innerShadow {
          let advanced = effect.advanced ?? LayerEffectAdvanced()
          // Shared documents retain participation and the inactive local angle.
          // Standalone style encoding keeps its historical explicit-local fallback.
          fields += [.init("uglg", .boolean(sharedLight != nil && effect.useGlobalLight)), .init("lagl", unit(sharedLight != nil ? effect.angle : effect.useGlobalLight ? style.lightAngle : effect.angle,"#Ang")),
            .init("Dstn", unit(effect.distance,"#Pxl")), .init("Ckmt",unit(effect.spread,"#Pxl")),
            .init("blur",unit(effect.size,"#Pxl")), .init("Nose",unit(Double(advanced.noise)*100,"#Prc")),
            .init("AntA",.boolean(advanced.antiAlias)), .init("TrnS",contour(advanced.contour))]
          if kind == .dropShadow { fields.append(.init("layerConceals",.boolean(advanced.knocksOut))) }
        } else if kind == .outerGlow || kind == .innerGlow {
          fields += [.init("GlwT",enumValue("BETE","SfBL")), .init("Ckmt",unit(effect.spread,"#Pxl")),
            .init("blur",unit(effect.size,"#Pxl")), .init("Nose",unit(0,"#Prc")), .init("ShdN",unit(0,"#Prc")),
            .init("AntA",.boolean(false)), .init("TrnS",contour()), .init("Inpr",unit(50,"#Prc"))]
          if kind == .innerGlow { fields.append(.init("glwS",enumValue("IGSr","SrcE"))) }
        } else if kind == .stroke {
          fields += [.init("Styl",enumValue("FStl",effect.position == .inside ? "InsF" : effect.position == .center ? "CtrF" : "OutF")),
            .init("Sz  ",unit(effect.size,"#Pxl")), .init("PntT",enumValue("FrFl","SClr"))]
        } else if kind == .gradientOverlay, let gradient = effect.gradient {
          fields += try PSDGradientFill.descriptor(gradient).items
        } else if kind == .patternOverlay, let fill = effect.pattern {
          guard let resource = patterns.first(where: { $0.id == fill.patternID }) else {
            throw CraftError.invalid("Missing embedded Photoshop Pattern Overlay resource.")
          }
          fields += try PSDPatternFill.fields(fill, pattern: resource).items
        }
        return .object(PSDDescriptor(single,items:fields))
      }
      if values.count == 1 { items.append(.init(single,values[0])) }
      else if !values.isEmpty { items.append(.init(multi,.list(values))) }
    }
    guard style.effects.allSatisfy({ effect in kinds.contains { $0.2 == effect.kind } }) else {
      throw CraftError.unsupported("PSD interchange currently supports shadows, glows, solid strokes, color overlays, gradient overlays and pattern overlays. Save other editable effects as Photato or export a flattened copy.")
    }
    return Data(repeating:0,count:4) + (try PSDDescriptor("null",items:items).encoded())
  }
  static func read(_ data: Data, globalAngle: Double = 120, globalAltitude: Double = 30) throws -> LayerStyle {
    guard data.count > 4, data.prefix(4).allSatisfy({ $0 == 0 }) else { throw CraftError.invalid("Invalid PSD layer-style version.") }
    let descriptor = try PSDDescriptor.read(Data(data.dropFirst(4)),padding:true)
    func flag(_ d: PSDDescriptor, _ key: String, _ fallback: Bool) throws -> Bool {
      guard let value=d[key] else { return fallback }
      guard case .boolean(let b)=value else { throw CraftError.invalid("Invalid layer-style flag.") };return b
    }
    func isAbsent(_ effect: PSDDescriptor) throws -> Bool {
      try !flag(effect, "present", true) && !flag(effect, "enab", true)
    }
    func number(_ d: PSDDescriptor, _ key: String, _ code: String, _ fallback: Double) throws -> Double {
      try PSDGradient.number(d[key],unit:code,fallback:fallback)
    }
    func enumeration(_ d: PSDDescriptor, _ key: String, _ expected: String) throws {
      guard let value=d[key] else { return }
      guard case .enumerated(_,let code)=value,code.text==expected else { throw CraftError.unsupported("Unrepresented layer-style \(key).") }
    }
    var style=LayerStyle();style.enabled=try flag(descriptor,"masterFXSwitch",true)
    style.scale=try number(descriptor,"Scl ","#Prc",100);style.lightAngle=globalAngle;style.lightAltitude=globalAltitude
    let inactive = ["ebbl", "ChFX"]
    let allowed = Set(["Scl ","masterFXSwitch","numModifyingFX"] + inactive + kinds.flatMap { [$0.0,$0.1] }.filter { !$0.isEmpty })
    if !PhotoshopCalibrationRuntime.isCalibrated {
      try PSDGradient.supported(descriptor,keys:allowed)
    }
    for key in inactive {
      if let value = descriptor[key] {
        guard case .object(let effect) = value, effect.classID.text == key, try isAbsent(effect) else {
          if PhotoshopCalibrationRuntime.isCalibrated {
            style.sourcePSDData = data
            continue
          }
          throw CraftError.unsupported("Unrepresented Photoshop layer effect \(key).")
        }
      }
    }
    for (single,multi,kind) in kinds {
      let values: [PSDValue]
      if !multi.isEmpty,let value=descriptor[multi] {
        guard case .list(let list)=value, (1...10).contains(list.count) else { throw CraftError.invalid("Invalid style effect list.") };values=list
      } else if let value=descriptor[single] { values=[value] } else { continue }
      for value in values {
        guard case .object(let d)=value,d.classID.text==single else { throw CraftError.invalid("Invalid style effect descriptor.") }
        if try isAbsent(d) { continue }
        let common: Set<String>=["enab","present","showInDialog","Md  ","Opct","Clr "]
        let specific: Set<String>
        switch kind {
        case .dropShadow,.innerShadow: specific=["uglg","lagl","Dstn","Ckmt","blur","Nose","AntA","TrnS","layerConceals"]
        case .innerGlow,.outerGlow: specific=["GlwT","Ckmt","blur","Nose","ShdN","AntA","TrnS","Inpr","glwS"]
        case .stroke: specific=["Styl","Sz  ","PntT","overprint"]
        case .gradientOverlay: specific=PSDGradientFill.descriptorKeys
        case .patternOverlay: specific=PSDPatternFill.descriptorKeys
        default: specific=[]
        }
        if !PhotoshopCalibrationRuntime.isCalibrated {
          try PSDGradient.supported(d,keys:common.union(specific))
        }
        var effect=LayerEffect(kind)
        effect.enabled=try flag(d,"enab",true);effect.opacity=Float(try number(d,"Opct","#Prc",100)/100)
        if let mode=d["Md  "] {
          guard case .enumerated(_,let code)=mode,
            let index=blends.firstIndex(of:code.text) else { throw CraftError.unsupported("Unrepresented effect blend mode.") }
          effect.blendMode=BlendMode.allCases[index]
        }
        if let color=d["Clr "] { effect.color=try PSDSolidColor.read(PSDDescriptor("null",items:[.init("Clr ",color)]).encoded()) }
        if kind == .gradientOverlay {
          let fields = d.items.filter { PSDGradientFill.descriptorKeys.contains($0.key.text) }
          effect.gradient = try PSDGradientFill.readFields(PSDDescriptor("null", items: fields))
        }
        if kind == .patternOverlay {
          let fields = d.items.filter { PSDPatternFill.descriptorKeys.contains($0.key.text) }
          effect.pattern = try PSDPatternFill.readFields(PSDDescriptor("null", items: fields)).fill
        }
        if kind == .dropShadow {
          var advanced = LayerEffectAdvanced()
          advanced.contour = try readDropShadowContour(d["TrnS"])
          advanced.antiAlias = try flag(d, "AntA", false)
          advanced.knocksOut = try flag(d, "layerConceals", true)
          let noise = try number(d, "Nose", "#Prc", 0)
          guard (0...100).contains(noise) else { throw CraftError.invalid("Invalid Photoshop Drop Shadow noise.") }
          advanced.noise = Float(noise / 100)
          if advanced != LayerEffectAdvanced() { effect.advanced = advanced }
        } else if let raw=d["TrnS"] {
          guard case .object(let contour)=raw,case .list(let points)=contour["Crv "],points.count==2 else { throw CraftError.unsupported("Custom layer-effect contours are not represented.") }
          for (i,point) in points.enumerated() {
            guard case .object(let p)=point,p["Hrzn"]?.number==Double(i*255),p["Vrtc"]?.number==Double(i*255) else { throw CraftError.unsupported("Custom layer-effect contours are not represented.") }
          }
        }
        if kind != .dropShadow && !PhotoshopCalibrationRuntime.isCalibrated {
          guard try !flag(d,"AntA",false), try flag(d,"layerConceals",true),
                try number(d,"Nose","#Prc",0)==0 else {
            throw CraftError.unsupported("Advanced contour/noise/knockout options for this effect are not represented.")
          }
        }
        if !PhotoshopCalibrationRuntime.isCalibrated {
          guard try !flag(d,"overprint",false), try number(d,"ShdN","#Prc",0)==0,
            try number(d,"Inpr","#Prc",50)==50 else { throw CraftError.unsupported("Advanced effect contour/noise/knockout options are not represented.") }
        }
        effect.useGlobalLight=try flag(d,"uglg",true);effect.angle=try number(d,"lagl","#Ang",120)
        effect.distance=try number(d,"Dstn","#Pxl",5);effect.spread=try number(d,"Ckmt","#Pxl",0)
        effect.size=try number(d,kind == .stroke ? "Sz  " : "blur","#Pxl",effect.size)
        if kind == .innerGlow || kind == .outerGlow { try enumeration(d,"GlwT","SfBL");try enumeration(d,"glwS","SrcE") }
        if kind == .stroke {
          try enumeration(d,"PntT","SClr")
          if case .enumerated(_,let position)=d["Styl"] {
            guard let p=["OutF":LayerEffect.StrokePosition.outside,"InsF":.inside,"CtrF":.center][position.text] else { throw CraftError.unsupported("Unrepresented stroke position.") }
            effect.position=p
          } else if d["Styl"] != nil { throw CraftError.invalid("Invalid stroke position.") }
        }
        try effect.validate();style.effects.append(effect)
      }
    }
    try style.validate();return style
  }
}
