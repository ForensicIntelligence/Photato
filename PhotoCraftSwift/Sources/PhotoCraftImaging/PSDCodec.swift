import CoreGraphics
import Foundation
import ImageIO
import PhotoCraftCore

// Bounded native PSD v1 / PSB v2 RGB/Gray/CMYK/Lab interchange, based on Adobe's public
// file-format specification and PhotoCraft's Rust psd/header, layer and compression modules.
// Unrepresented rich layers fail explicitly. They are never flattened on import.
struct PSDReader {
  private let storage: PSDByteStorage
  private let start: Int
  private let count: Int
  private let metadataBudget: PSDMetadataBudget
  var byteCount: Int { count }
  private(set) var offset = 0
  var remaining: Int { offset >= 0 && offset <= count ? count - offset : 0 }
  // Materialize retained metadata only. Nested sections/channels use view(),
  // avoiding whole-file loads and repeated complete section copies.
  var data: Data { get throws {
    try metadataBudget.reserve(count)
    return try storage.bytes(at: start, count: count)
  } }
  init(data: Data, offset: Int = 0) {
    self.offset = offset
    storage = .memory(data)
    start = 0
    count = data.count
    metadataBudget = PSDMetadataBudget()
  }
  init(file: PSDFileSource) {
    storage = .file(file)
    start = 0
    count = file.count
    metadataBudget = PSDMetadataBudget()
  }
  init(storage: PSDByteStorage, range: Range<Int>) {
    self.init(storage: storage, start: range.lowerBound, count: range.count,
      metadataBudget: PSDMetadataBudget())
  }
  static func joining(_ views: [PSDReader], validating source: PSDReader) throws -> PSDReader {
    let sequence = try PSDByteSequence(views.map {
      PSDByteSequence.Input(storage: $0.storage, start: $0.start + $0.offset, count: $0.remaining)
    }, original: source.storage)
    return PSDReader(storage: .assembled(sequence), range: 0..<sequence.count)
  }
  func validateUnchanged() throws { try storage.validateUnchanged() }
  private init(storage: PSDByteStorage, start: Int, count: Int, metadataBudget: PSDMetadataBudget) {
    self.storage = storage
    self.start = start
    self.count = count
    self.metadataBudget = metadataBudget
  }
  mutating func view(_ count: Int) throws -> PSDReader {
    guard offset >= 0, offset <= self.count, count >= 0, count <= remaining else {
      throw CraftError.invalid("Truncated PSD section at byte \(offset).")
    }
    defer { offset += count }
    return PSDReader(storage: storage, start: start + offset, count: count, metadataBudget: metadataBudget)
  }
  mutating func bytes(_ count: Int) throws -> Data {
    guard offset >= 0, offset <= self.count, count >= 0, count <= remaining,
      count <= PSDCodec.maximumInputBytes else {
      throw CraftError.invalid("Truncated PSD section at byte \(offset).")
    }
    defer { offset += count }
    return try storage.bytes(at: start + offset, count: count)
  }
  mutating func retainedBytes(_ count: Int) throws -> Data {
    try metadataBudget.reserve(count)
    return try bytes(count)
  }
  mutating func retainSource(_ count: Int, in backing: RasterTileStore) throws -> FileBackedSource {
    let source = try view(count)
    return try backing.retainSource(byteCount: count) { offset, length in
      try source.storage.bytes(at: source.start + offset, count: length)
    }
  }
  mutating func consumePadding(_ byte: UInt8) throws -> Bool {
    guard offset >= 0, offset <= count else { return false }
    defer { offset = count }
    return try storage.padding(at: start + offset, count: count - offset, byte: byte)
  }
  mutating func number(_ count: Int) throws -> UInt64 {
    guard (1...8).contains(count), count <= remaining else {
      throw CraftError.invalid("Invalid or truncated PSD number at byte \(offset).")
    }
    let value = try storage.number(at: start + offset, count: count)
    offset += count
    return value
  }
  mutating func u8() throws -> UInt8 { UInt8(try number(1)) }
  mutating func u16() throws -> Int { Int(try number(2)) }
  mutating func i16() throws -> Int { Int(Int16(bitPattern: UInt16(try number(2)))) }
  mutating func u32() throws -> Int { Int(try number(4)) }
  mutating func i32() throws -> Int { Int(Int32(bitPattern: UInt32(try number(4)))) }
  mutating func string(_ count: Int) throws -> String {
    String(decoding: try bytes(count), as: UTF8.self)
  }
  mutating func length(_ count: Int) throws -> Int {
    let value = try number(count)
    guard let result = Int(exactly: value) else {
      throw CraftError.invalid("Photoshop section length exceeds the addressable size.")
    }
    return result
  }
  mutating func section(lengthBytes: Int = 4) throws -> PSDReader {
    try view(length(lengthBytes))
  }
}
struct PSDWriter {
  var data = Data()
  mutating func n(_ value: Int, _ count: Int) {
    let bits = UInt64(truncatingIfNeeded: value)
    for i in (0..<count).reversed() { data.append(UInt8(truncatingIfNeeded: bits >> (i * 8))) }
  }
  mutating func text(_ s: String) { data.append(contentsOf: s.utf8) }
  mutating func section(_ d: Data, lengthBytes: Int = 4) {
    n(d.count, lengthBytes)
    data.append(d)
  }
}
public enum PSDCodec {
  package static let fillVariationTag = "PtFV"
  package static let fillVariationTagLimit = 96 * 1_024
  package static let fillBackgroundVariationVersion = 4
  package static let generatedImageVariationVersion = 5
  package static let promptEditVariationVersion = 6
  package static let referenceFillVariationVersion = 7
  package static let fillContextTag = "PtFC"
  package static var supportedSmartFilterKinds: [RasterFilter.Kind] { PSDSmartFilters.classes.keys.sorted { $0.rawValue < $1.rawValue } }
  public static let maximumInputBytes = 512 * 1024 * 1024
  /// Implementation admission, not a claim about the PSB format's upper size.
  public static let maximumFileBytes = 4_398_046_511_104
  public static let maximumMetadataBytes = 512 * 1024 * 1024
  public static let maximumPSDFileBytes = 2_147_483_648
  public static let pagedWorkingHeapReserveBytes = 16 * 1024 * 1024
  public static let fileReadWindowBytes = PSDFileSource.pageBytes
  public static let maximumFileCacheBytes =
    PSDFileSource.pageBytes * PSDFileSource.maximumCachedPages

  public static func read(_ url: URL, name: String? = nil) throws -> CraftDocument {
    try PSDFileSource.withStableMetadata(url) { source in
      try read(
        PSDReader(file: source), name: name ?? url.deletingPathExtension().lastPathComponent,
        paging: PSDRasterPaging.Context())
    }
  }

  private static func matchesShapeAlpha(_ channel: PSDChannelReader, surface: Surface, depth: Int) throws -> Bool {
    for y in 0..<surface.height {
      try Task.checkCancellation()
      let row = try channel.nextRow()
      for x in 0..<surface.width {
        if try PSDChannelCodec.sample(row, x, depth: depth) != surface.pixel(x: x, y: y).a { return false }
      }
    }
    return true
  }

  private static func readMaskSurface(_ channel: PSDChannelReader?, bounds: PSDMaskRecord.Bounds,
    depth: Int, pixelDepth: PixelDepth, outside: Float, paging: PSDRasterPaging.Context?
  ) throws -> Surface {
    let fill = Pixel(outside, outside, outside)
    if !bounds.empty, let channel, let paging {
      if bounds.width > Surface.maximumDensePixels / bounds.height {
        return try PSDRasterPaging.sparseLayer(width: bounds.width, height: bounds.height, depth: pixelDepth,
          channels: [channel], context: paging, clampMask: true)
      }
      return try PSDRasterPaging.layer(width: bounds.width, height: bounds.height, depth: pixelDepth, components: 1,
        fill: fill, mask: true, context: paging) { _ in [try channel.nextRow()] }
    }
    var surface = try Surface(width: max(1, bounds.width), height: max(1, bounds.height),
      depth: pixelDepth, fill: fill)
    if !bounds.empty, let channel {
      for y in 0..<bounds.height {
        try Task.checkCancellation()
        let row = try channel.nextRow()
        for x in 0..<bounds.width {
          let value = unit(try PSDChannelCodec.sample(row, x, depth: depth))
          surface.setPixel(x: x, y: y, Pixel(value, value, value))
        }
      }
    }
    return surface
  }

  private static func storageBytes(width: Int, height: Int) -> Int {
    let side = Surface.tileSide
    return ((width + side - 1) / side) * ((height + side - 1) / side) * side * side * 16
  }
  static let keys = [
    "norm", "diss", "dark", "mul ", "idiv", "lbrn", "dkCl", "lite", "scrn", "div ", "lddg", "lgCl",
    "over", "sLit", "hLit", "vLit", "lLit", "pLit", "hMix", "diff", "smud", "fsub", "fdiv", "hue ",
    "sat ", "colr", "lum ",
  ]
  struct Record {
    var name: String
    var x: Int
    var y: Int
    var w: Int
    var h: Int
    var channels: [(Int, Int)]
    var blend: BlendMode
    var opacity: Float
    var visible: Bool
    var protection: LayerProtection
    var mask: PSDMaskRecord?
    var blendIf: BlendIfSettings?
    var tags: [String: Data]
    var style: LayerStyle?
    var section: Int
    var passThrough: Bool
    var clipped: Bool
    var placedLayerID: UUID?
  }
  public static func decodePackBits(_ data: Data, expected: Int) throws -> [UInt8] {
    try decodePackBits(PSDReader(data: data), expected: expected)
  }
  static func decodePackBits(_ source: PSDReader, expected: Int) throws -> [UInt8] {
    guard expected >= 0, expected <= Surface.maxDimension * 4 else {
      throw CraftError.invalid("PSD row exceeds the size limit.")
    }
    var r = source
    var out: [UInt8] = []
    out.reserveCapacity(expected)
    while out.count < expected {
      let code = Int(Int8(bitPattern: try r.u8()))
      if code >= 0 {
        let count = code + 1
        guard count <= expected - out.count else {
          throw CraftError.invalid("PackBits literal exceeds the row.")
        }
        out.append(contentsOf: try r.bytes(count))
      } else if code != -128 {
        let count = 1 - code
        guard count <= expected - out.count else {
          throw CraftError.invalid("PackBits repeat exceeds the row.")
        }
        out.append(contentsOf: repeatElement(try r.u8(), count: count))
      }
    }
    if r.remaining > 0 {
      guard try r.consumePadding(128) else {
        throw CraftError.invalid("Unexpected trailing PackBits bytes.")
      }
    }
    return out
  }
  public static func read(_ data: Data, name: String = "Imported PSD") throws -> CraftDocument {
    guard data.count <= maximumInputBytes else {
      throw CraftError.invalid("PSD exceeds the 512 MiB input limit.")
    }
    return try read(PSDReader(data: data), name: name)
  }
  /// API Data retains its container and metadata/workspace heap admission. The
  /// same paged assembly serves native files; sample pages have separate disk bounds.
  public static func readPaged(_ data: Data, name: String = "Imported PSD",
    heapByteLimit: Int = 1_073_741_824,
    scratchByteLimit: Int = RasterTileStore.defaultMaximumBytes) throws -> CraftDocument {
    try readPaged(.memory(data), name: name, heapByteLimit: heapByteLimit, scratchByteLimit: scratchByteLimit)
  }
  public static func readPaged(_ source: EmbeddedSourceBytes, name: String = "Imported PSD",
    heapByteLimit: Int = 1_073_741_824,
    scratchByteLimit: Int = RasterTileStore.defaultMaximumBytes) throws -> CraftDocument {
    let data = source.data
    let limit = source.isFileBacked ? SmartObject.maximumFileBackedSourceBytes : maximumInputBytes
    guard data.count <= limit, (0...1_073_741_824).contains(heapByteLimit) else {
      throw CraftError.invalid("Invalid paged Photoshop input budget.")
    }
    return try read(PSDReader(data:data),name:name,
      paging:PSDRasterPaging.Context(heapByteLimit:heapByteLimit,scratchByteLimit:scratchByteLimit))
  }
  private struct DeferredPlacedLayers {
    let indices: [Int]
    let sources: [String: PSDSmartObjects.File]
    let filterMasks: [String: PSDSmartFilters.Mask]
  }

  private enum StoredRGB32PreviewLayout {
    case hierarchy, flatStack
  }

  private struct DeferredStoredRGB32Preview {
    let layout: StoredRGB32PreviewLayout
    let source: PSDReader
    let channels: Int
    let hasAlpha: Bool
    let format: PSDFileFormat
    let remainingHeapBytes: Int
  }

  private struct DecodedDocument {
    var document: CraftDocument
    var placedLayers: DeferredPlacedLayers?
    var readArtboards: Bool = false
    var storedRGB32Preview: DeferredStoredRGB32Preview?
  }

  /// Generator settings are carried as document metadata, without invoking its extensions.
  private static func validateGeneratorExtension(_ data: Data) throws {
    let record = try PSDDescriptor.read(data, padding: true)
    guard record.classID.text == "null", record.items.count == 1,
          case .object = record["generatorSettings"] else {
      throw CraftError.unsupported("Unrecognized Photoshop extension settings.")
    }
  }

  private struct DecodeFrame {
    let source: PSDReader
    var decoded: DecodedDocument
    var nextPlacement = 0
  }

  private struct PendingParent {
    let frame: DecodeFrame
    let layerIndex: Int
    let placement: PSDSmartObjects.Placement
  }

  static func read(_ source: PSDReader, name: String, tiffComposite: Surface? = nil,
    tiffNativeComposite: NativeModeRaster? = nil, paging: PSDRasterPaging.Context? = nil) throws -> CraftDocument {
    var frame = DecodeFrame(source: source, decoded: try readContainer(source, name: name,
      tiffComposite: tiffComposite, tiffNativeComposite: tiffNativeComposite, paging: paging))
    let startingDepth = SmartObjectIO.nesting
    var parents: [PendingParent] = []
    // Parse each Photoshop container independently, then restore its sources in
    // postorder. Retain parent state in the array instead of the worker stack.
    while true {
      try Task.checkCancellation()
      if let assets = frame.decoded.placedLayers, frame.nextPlacement < assets.indices.count {
        let index = assets.indices[frame.nextPlacement]
        frame.nextPlacement += 1
        let placement = try PSDSmartObjects.placement(frame.decoded.document.layers[index], files: assets.sources)
        let depth = startingDepth + parents.count
        if let name = try SmartObjectIO.photoshopDocumentName(placement.file.source, fileName: placement.file.name) {
          try SmartObjectIO.checkNesting(depth)
          let reader = PSDReader(data: placement.file.data)
          let child = try readContainer(reader, name: name, tiffComposite: nil, tiffNativeComposite: nil,
            paging: PSDRasterPaging.Context(heapByteLimit: SmartObjectIO.maximumDecodedBytes,
              sharedBacking: paging?.backing))
          parents.append(PendingParent(frame: frame, layerIndex: index, placement: placement))
          frame = DecodeFrame(source: reader, decoded: child)
        } else {
          try restore(placement, at: index, in: &frame, nestingDepth: depth)
        }
      } else {
        if let witness = frame.decoded.storedRGB32Preview {
          try verifyStoredRGB32Preview(witness, document: &frame.decoded.document)
        }
        if frame.decoded.placedLayers != nil {
          if frame.decoded.readArtboards { try PSDArtboards.read(into: &frame.decoded.document) }
          try PSDLayerComps.read(into: &frame.decoded.document)
          try frame.decoded.document.validate()
          try frame.source.validateUnchanged()
        }
        guard let parent = parents.popLast() else { return frame.decoded.document }
        let document = frame.decoded.document
        frame = parent.frame
        try restore(parent.placement, at: parent.layerIndex, in: &frame,
          nestingDepth: startingDepth + parents.count, decodedSource: document)
      }
    }
  }

  private static func restore(_ placement: PSDSmartObjects.Placement, at index: Int, in frame: inout DecodeFrame,
    nestingDepth: Int, decodedSource: CraftDocument? = nil) throws {
    var layer = frame.decoded.document.layers[index]
    try SmartObjectIO.$nesting.withValue(nestingDepth) {
      try PSDSmartObjects.restore(&layer, placement: placement, in: frame.decoded.document,
        filterMasks: frame.decoded.placedLayers?.filterMasks ?? [:], decodedSource: decodedSource)
    }
    try PSDText.restore(&layer, in: frame.decoded.document)
    frame.decoded.document.layers[index] = layer
  }

  @inline(never)
  private static func readContainer(_ source: PSDReader, name: String, tiffComposite: Surface?,
    tiffNativeComposite: NativeModeRaster?, paging suppliedPaging: PSDRasterPaging.Context?) throws -> DecodedDocument {
    try Task.checkCancellation()
    var r = source
    guard try r.string(4) == "8BPS" else { throw CraftError.invalid("This is not a PSD file.") }
    guard let format = PSDFileFormat(rawValue: try r.u16()) else {
      throw CraftError.unsupported("Unsupported Photoshop file version; expected PSD or PSB.")
    }
    let maximumContainerBytes = tiffComposite != nil ? TIFFContainer.classicFileMaximumBytes
      : format == .psd ? maximumPSDFileBytes : maximumFileBytes
    guard source.byteCount <= maximumContainerBytes else {
      throw CraftError.invalid("Photoshop file exceeds the selected container's file budget.")
    }
    guard try r.bytes(6).allSatisfy({ $0 == 0 }) else {
      throw CraftError.invalid("Invalid PSD reserved header.")
    }
    let channels = try r.u16()
    let height = try r.u32()
    let width = try r.u32()
    let depth = try r.u16()
    let mode = try r.u16()
    guard width <= format.maximumDimension, height <= format.maximumDimension else {
      throw CraftError.invalid("Photoshop dimensions exceed this container's format limit.")
    }
    if mode == 7 {
      guard tiffComposite == nil, tiffNativeComposite == nil else { throw CraftError.unsupported("Multichannel Photoshop layer payloads are not used inside TIFF.") }
      return DecodedDocument(document: try PSDMultichannelStorage.read(r, width: width, height: height, depth: depth,
        channels: channels, format: format, name: name, paging: suppliedPaging))
    }
    if mode == 0 || mode == 2 {
      guard tiffComposite == nil, tiffNativeComposite == nil else { throw CraftError.unsupported("Restricted Photoshop layer payloads are not used inside TIFF.") }
      return DecodedDocument(document: try PSDRestrictedStorage.read(r, width: width, height: height, depth: depth, mode: mode,
        channels: channels, format: format, name: name))
    }
    let colorMode = try PSDModeStorage.mode(mode), colorChannels = colorMode.componentCount
    let usesProcessBackground = colorMode == .cmyk || colorMode == .lab
    let pixelDepth: PixelDepth = depth == 8 ? .u8 : depth == 16 ? .u16 : .f32
    guard [8, 16, 32].contains(depth), colorMode.depths.contains(pixelDepth),
      (colorChannels...56).contains(channels) else {
      throw CraftError.unsupported("Unsupported Photoshop mode/depth or total channel count.")
    }
    if colorMode != .rgb {
      guard height > 0, width > 0, width <= NativeModeRaster.maximumDocumentPixels / height else {
        throw CraftError.unsupported("Native mode PSD/PSB dimensions exceed the document limit.")
      }
    }
    // Data admission remains bounded; large compressed component images still
    // need paged decoded samples, including RasterIO and isolated API jobs.
    let paging = try suppliedPaging ?? (colorMode != .rgb ? PSDRasterPaging.Context():nil)
    var doc = try CraftDocument(width: width, height: height, depth: pixelDepth, name: name)
    let colorData = try r.section().data
    guard
      colorData.isEmpty || (depth == 32 && colorData.starts(with: Data("hdrt".utf8)))
    else {
      throw CraftError.unsupported("Unexpected color-mode data in this PSD.")
    }
    var resources = try r.section()
    let resourceData = try resources.data
    let resourceBlocks = try PSDImageResources.blocks(resourceData)
    let importedLight = try PSDGlobalLight.read(resourceBlocks)
    doc.globalLight = importedLight
    let styleGlobalAngle = importedLight?.angle ?? 120
    var profile: Data?
    while resources.remaining > 0 {
      guard try resources.string(4) == "8BIM" else {
        throw CraftError.invalid("Invalid image resource signature.")
      }
      let id = try resources.u16()
      let length = Int(try resources.u8())
      let resourceName = String(data: try resources.bytes(length), encoding: .macOSRoman) ?? "Path"
      if (length + 1) % 2 != 0 { _ = try resources.bytes(1) }
      let count = try resources.u32()
      let content = try resources.bytes(count)
      if count % 2 != 0 { _ = try resources.bytes(1) }
      if id == 1039 { profile = content }
      if id == 1041, content.first == 1 { doc.profileIsUntagged = true }
      if id == 1025 || (2000...2997).contains(id) {
        var paths = doc.paths ?? []
        paths.append(
          NamedPath(
            name: id == 1025 ? "Work Path" : (resourceName.isEmpty ? "Path" : resourceName),
            path: try PSDPaths.read(content, width: width, height: height), isWorkPath: id == 1025))
        doc.paths = paths
      }
      if id == 1005 {
        var resolution = PSDReader(data: content)
        let horizontal = Double(try resolution.u32()) / 65536
        let horizontalUnit = try resolution.u16()
        _ = try resolution.u16()
        let vertical = Double(try resolution.u32()) / 65536
        let verticalUnit = try resolution.u16()
        _ = try resolution.u16()
        // Resolution values are stored in pixels/inch; units select how the UI displays them.
        guard (1...2).contains(horizontalUnit), (1...2).contains(verticalUnit),
          horizontal >= 1, vertical >= 1, abs(horizontal - vertical) < 0.01
        else {
          throw CraftError.unsupported(
            "Unequal horizontal/vertical PSD resolutions are not supported yet.")
        }
        doc.resolution = horizontal
      }
    }
    // Preserve all image resource blocks in the development archive, including unknown metadata.
    doc.sourceMetadata = ["psdResources": resourceData, "psdColorModeData": colorData]
    doc.vanishingPoint = try PSDVanishingPoint.read(resourceBlocks,width:width,height:height)
    if doc.vanishingPoint != nil { doc.sourceMetadata?[PSDVanishingPoint.importedKey] = Data([1]) }
    try PSDGuides.read(into:&doc)
    doc.sourceICC = profile
    if colorMode == .rgb {
      doc.workingICC = try ColorManagement.importedProfile(profile, depth: doc.depth)
    } else {
      doc.modeDescriptor = try DocumentModeDescriptor(mode: colorMode, depth: pixelDepth,
        profile: PSDModeStorage.profile(profile, mode: colorMode, depth: pixelDepth))
    }
    var layerSection = try r.section(lengthBytes: format.sectionLengthBytes)
    var info =
      layerSection.remaining > 0
      ? try layerSection.section(lengthBytes: format.sectionLengthBytes) : PSDReader(data: Data())
    var mergedTransparency = false
    var filterCacheViews:[String:PSDReader]=[:]
    var linkViews: [String: PSDReader] = [:]
    if layerSection.remaining > 0 {
      let global = try layerSection.section()
      guard global.remaining == 0 || global.remaining >= 13 else {
        throw CraftError.invalid("Invalid global mask info.")
      }
      doc.sourceMetadata?["psdGlobalMask"] = try global.data
      var tags = Set<String>()
      while layerSection.remaining >= 12 {
        guard ["8BIM", "8B64"].contains(try layerSection.string(4)) else {
          throw CraftError.invalid("Invalid global PSD tag.")
        }
        let tag = try layerSection.string(4)
        let length = try layerSection.length(format.tagLengthBytes(tag))
        let contentView = try layerSection.view(length)
        _ = try layerSection.bytes((4 - length % 4) % 4)
        guard tags.insert(tag).inserted else {
          throw CraftError.invalid("Duplicate global PSD block.")
        }
        if ["Lr16", "Lr32", "Layr"].contains(tag) {
          let expectedTag = depth == 16 ? "Lr16" : depth == 32 ? "Lr32" : "Layr"
          guard tag == expectedTag, info.remaining == 0 else {
            throw CraftError.unsupported("Conflicting PSD layer-depth sections.")
          }
          info = contentView
          continue
        }
        if ["FEid","FXid"].contains(tag) {
          filterCacheViews[tag]=contentView
          if length<=PSDSmartFilters.maximumRetainedCacheBytes {doc.sourceMetadata?["psdGlobal_"+tag]=try contentView.data}
          continue
        }
        if PSDSmartObjects.linkKeys.contains(tag) {
          linkViews[tag] = contentView
          // The editable sources own their bytes. Keep legacy metadata for
          // small blocks without duplicating a large aggregate of originals.
          if length <= SmartObject.maximumSourceBytes {
            doc.sourceMetadata?["psdGlobal_" + tag] = try contentView.data
          }
          continue
        }
        let content = try contentView.data
        if ["Mt16", "Mt32", "Mtrn"].contains(tag) {
          mergedTransparency = true
          doc.sourceMetadata?["psdGlobal_" + tag] = content
        } else if tag == "pths" {
          let names = try PSDPaths.readNames(content)
          let indices = (doc.paths ?? []).indices.filter { doc.paths?[$0].isWorkPath == false }
          guard names.count == indices.count else {
            throw CraftError.invalid("PSD path names and resources disagree.")
          }
          for (i, name) in zip(indices, names) { doc.paths?[i].name = name }
        } else if tag == "LMsk" {
          // User-mask overlay color/opacity; not a layer coverage channel.
          guard (13...16).contains(content.count), content[12] == 128 else {
            throw CraftError.unsupported("Unrecognized PSD user-mask display metadata.")
          }
          doc.sourceMetadata?["psdGlobal_LMsk"] = content
        } else if tag == "extn" {
          try validateGeneratorExtension(content)
          doc.sourceMetadata?["psdGlobal_extn"] = content
        } else {
          if tag == "OCIO" {
            let icc = try PSDColorMetadata.usesICC(content)
            let unmanaged = try (colorMode == .rgb && PSDColorMetadata.permitsUnmanagedRGB(
              content, untagged: doc.profileIsUntagged == true, hasEmbeddedICC: profile != nil))
              || (colorMode == .lab && PSDColorMetadata.isNeutralUnmanaged(content))
            guard icc || unmanaged else {
              throw CraftError.unsupported("OpenColorIO-managed or unrepresented Photoshop color metadata is not ported yet.")
            }
          }
          if PSDArtboards.keys.contains(tag) { _ = try PSDArtboards.global(content) }
          let allowTxt2 = tag == "Txt2" && PhotoshopCalibrationRuntime.isCalibrated
          guard allowTxt2 || ["Patt", "Pat2", "Pat3", "FMsk", "cinf", "CAI ", "OCIO", "GenI", "Anno"].contains(tag) || PSDArtboards.keys.contains(tag)
          else {
            throw CraftError.unsupported("Global PSD block '\(tag)' is not ported yet.")
          }
          doc.sourceMetadata?["psdGlobal_" + tag] = content
        }
      }
      guard try layerSection.consumePadding(0) else {
        throw CraftError.invalid("Invalid global PSD padding.")
      }
    }
    var patternBytes = 0
    for key in PSDPatterns.keys {
      guard let block = doc.sourceMetadata?["psdGlobal_" + key] else { continue }
      let patterns = try PSDPatterns.read(block, tileBudget: 536_870_912 - patternBytes)
      for pattern in patterns {
        if let previous = doc.pattern(pattern.id) {
          guard try PSDPatterns.exact([previous], [pattern]) else {
            throw CraftError.invalid("Conflicting embedded PSD pattern identifiers.")
          }
        } else {
          doc.patterns = (doc.patterns ?? []) + [pattern]
          patternBytes += pattern.surface.allocatedBytes
        }
      }
      try PatternArchive.validate(doc.patterns ?? [])
    }
    let signedCount = info.remaining == 0 ? 0 : try info.i16()
    mergedTransparency = mergedTransparency || signedCount < 0
    let count = abs(signedCount)
    guard count <= LayerLimits.maximumPhotoshopRecords else {
      throw CraftError.invalid("PSD exceeds the layer/group record limit.")
    }
    // TIFF's adapter contains layer records only. Its separately supplied raster
    // owns transparency; a negative Photoshop layer count does not add a PSD
    // merged plane to the adapter header. Ordinary PSD/PSB validation stays strict.
    let imageChannels=try PSDAuxiliaryChannels.imageChannels(channels,process:colorChannels,
      transparency:tiffComposite == nil && mergedTransparency)
    let auxiliaryCount=channels-imageChannels
    if tiffComposite != nil,auxiliaryCount>0 {throw CraftError.unsupported("TIFF auxiliary planes need TIFF ExtraSamples mapping; no channel is discarded.")}
    var records: [Record] = []
    var decodedBudget = patternBytes + (tiffComposite?.allocatedBytes ?? 0)
    for _ in 0..<count {
      let top = try info.i32()
      let left = try info.i32()
      let bottom = try info.i32()
      let right = try info.i32()
      // Photoshop 2026 can store a procedural fill without a layer preview
      // as (top: 0, left: 0, bottom: -1, right: 0). Check its type below.
      let emptyFillPreview = top == 0 && left == 0 && bottom == -1 && right == 0
      let w = right - left
      let h = emptyFillPreview ? 0 : bottom - top
      guard w >= 0, h >= 0, (w == 0) == (h == 0) else {
        throw CraftError.invalid("Invalid PSD layer bounds.")
      }
      _ = try Surface(width: max(1, w), height: max(1, h))
      // Empty group/divider bounds carry no pixel samples. Charging a fake 1x1
      // tile for every record rejects a large hierarchy without owning that data.
      if w > 0 && h > 0 {
        if let paging {try paging.admitRaster(bytes:storageBytes(width:w,height:h))}
        else {decodedBudget += storageBytes(width:w,height:h)}
      }
      if colorMode != .rgb, paging == nil {
        decodedBudget += max(1, w) * max(1, h) * (colorChannels + 1) * (depth / 8)
      }
      guard decodedBudget <= 512 * 1024 * 1024, abs(Double(left)) <= 1_000_000,
        abs(Double(top)) <= 1_000_000
      else { throw CraftError.invalid("PSD layers exceed the memory or coordinate budget.") }
      let channelCount = try info.u16()
      guard (0...(colorChannels + 3)).contains(channelCount) else {
        throw CraftError.unsupported("Unsupported PSD layer channel count.")
      }
      var channelInfo: [(Int, Int)] = []
      var ids = Set<Int>()
      for _ in 0..<channelCount {
        let id = try info.i16()
        let length = try info.length(format.sectionLengthBytes)
        guard ((-3 ... -1).contains(id) || (0..<colorChannels).contains(id)), ids.insert(id).inserted else {
          throw CraftError.unsupported("Unsupported or duplicate PSD layer channel.")
        }
        channelInfo.append((id, length))
      }
      guard try info.string(4) == "8BIM" else {
        throw CraftError.invalid("Invalid PSD layer channels or blend signature.")
      }
      let key = try info.string(4)
      guard keys.contains(key) || key == "pass" else {
        throw CraftError.unsupported("PSD blend mode \(key) is not supported.")
      }
      let opacity = Float(try info.u8()) / 255
      let clipping = try info.u8()
      let flags = try info.u8()
      _ = try info.u8()
      guard clipping <= 1 else { throw CraftError.invalid("Invalid PSD clipping flag.") }
      var extra = try info.section()
      let mask = try PSDMaskRecord.read(extra.section().data)
      guard mask != nil || (!ids.contains(-2) && !ids.contains(-3)) else {
        throw CraftError.invalid("PSD mask record and channels disagree.")
      }
      let blendIf = try PSDBlendIf.read(extra.section().data, mode: colorMode)
      let length = Int(try extra.u8())
      var layerName = String(data: try extra.bytes(length), encoding: .macOSRoman) ?? "Layer"
      let padding = (4 - (length + 1) % 4) % 4
      _ = try extra.bytes(padding)
      var protection = try PSDLayerProtection.decode(layerFlags: UInt8(flags), record: nil)
      var tags: [String: Data] = [:]
      var section = 0
      var sectionBlend = key
      var placedLayerID: UUID?
      while extra.remaining >= 12 {
        guard ["8BIM", "8B64"].contains(try extra.string(4)) else {
          throw CraftError.unsupported("Unknown PSD tagged-block signature.")
        }
        let tag = try extra.string(4)
        let size = try extra.length(format.tagLengthBytes(tag))
        let content = try extra.retainedBytes(size)
        if size % 2 != 0 { _ = try extra.bytes(1) }
        guard tags[tag] == nil else { throw CraftError.invalid("Duplicate PSD layer block.") }
        tags[tag] = content
        if colorMode != .rgb,
          ["TySh", "SoLd", "SoLE", "PlLd", "SoCo", "PtFl", "GdFl", "levl", "curv", "hue2", "blnc", "clrL", "vibA", "blwh", "phfl", "mixr", "selc", "expA", "thrs", "post", "nvrt", "grdm"].contains(tag) {
          throw CraftError.unsupported("Editable Photoshop content '\(tag)' in \(colorMode.title) is not ported yet; pixels are not silently flattened.")
        }
        switch tag {
        case "levl", "curv", "hue2", "blnc", "clrL", "vibA", "blwh", "phfl", "mixr", "selc", "expA", "thrs", "post", "nvrt", "grdm", "PtFl", "GdFl":
          if tag == "clrL" {
            _ = try PSDColorLookup.read(content)
          } else if PSDClassicAdjustment.keys.contains(tag) {
            _ = try PSDColorVibrance.readAdjustment(content, key: tag)
          } else if tag == "grdm" {
            _ = try PSDGradientMap.read(content)
          } else if tag == "GdFl" {
            _ = try PSDGradientFill.read(content)
          } else if tag == "PtFl" {
            _ = try PSDPatternFill.read(content)
          } else if tag == "levl" {
            _ = try PSDLevels.read(content)
          } else if tag == "curv" {
            _ = try PSDCurves.read(content)
          } else if tag == "hue2" {
            _ = try PSDHueSaturation.read(content)
          } else if tag == "thrs" || tag == "post" {
            _ = try PSDTonalSteps.read(content, kind: tag == "thrs" ? .threshold : .posterize)
          } else if tag == "nvrt" {
            guard content.isEmpty else { throw CraftError.invalid("Invalid PSD Invert adjustment block.") }
          } else {
            _ = try PSDColorBalance.read(content)
          }
          // RGB gradient-stop components already use the retained document profile.
          // Admit this bounded 8/16-bit case independently of profile-dependent tone
          // layers and other gradient color models. RGB/32 descriptors remain separate.
          let profileCoordinateGradient: Bool
          if tag == "GdFl", depth != 32 {
            let fill = try PSDGradientFill.read(content)
            profileCoordinateGradient = fill.gradient.colors.allSatisfy {
              if case .rgb = $0.color { return true }; return false
            }
          } else { profileCoordinateGradient = false }
          // Bounded RGB Exposure evaluates the retained document profile.
          let profileCoordinateExposure = tag == "expA" && depth != 32
          if let profile, !profileCoordinateGradient, !profileCoordinateExposure {
            let source = CGColorSpace(iccData: profile as CFData)
            let linearLookup:Bool
            if tag == "clrL", depth == 32, source?.model == .rgb {linearLookup=try ICCProfile.isLinear(profile)}
            else {linearLookup=false}
            guard
              source == (try RasterIO.colorSpace())
                || (depth == 32 && source == CGColorSpace(name: CGColorSpace.linearSRGB))
                || linearLookup
            else {
              throw CraftError.unsupported(
                "Editable PSD fill and tone layers require an sRGB document profile.")
            }
          }
        case "SoCo":
          _ = try PSDSolidColor.read(content)
        case "vscg", "vstk", "vogk", "vowv", "sn2P":
          break // Validated together with the shape path and raster cache.
        case "vmsk", "vsms":
          _ = try PSDPaths.readMask(content, width: doc.width, height: doc.height)
        case "lsct", "lsdk":
          guard section == 0, [4, 12, 16].contains(content.count) else {
            throw CraftError.invalid("Invalid PSD group divider.")
          }
          var divider = PSDReader(data: content)
          section = try divider.u32()
          guard (0...3).contains(section) else {
            throw CraftError.invalid("Invalid PSD group kind.")
          }
          if divider.remaining >= 8 {
            guard try divider.string(4) == "8BIM" else {
              throw CraftError.invalid("Invalid group blend signature.")
            }
            sectionBlend = try divider.string(4)
            guard keys.contains(sectionBlend) || sectionBlend == "pass" else {
              throw CraftError.unsupported("Unsupported PSD group blend mode.")
            }
          }
          if divider.remaining == 4, try divider.u32() != 0 {
            throw CraftError.unsupported("PSD scene groups are not ported yet.")
          }
        case "luni":
          var unicode = PSDReader(data: content)
          let n = try unicode.u32()
          guard n <= 100_000 else { throw CraftError.invalid("PSD layer name is too long.") }
          var units: [UInt16] = []
          for _ in 0..<n { units.append(UInt16(try unicode.u16())) }
          layerName = String(decoding: units, as: UTF16.self)
        case "brst":
          let channels=try PSDChannelBlending.read(content)
          guard colorMode == .rgb || channels.isEmpty else{throw CraftError.unsupported("Non-RGB PSD channel restrictions are not implemented yet.")}
        case "lspf":
          protection = try PSDLayerProtection.decode(layerFlags: UInt8(flags), record: content)
        case "TySh": _ = try PSDText.descriptor(content)
        case "SoLd", "SoLE":
          let descriptor = try PSDSmartObjects.descriptor(content)
          if tag == "SoLd" || tags["SoLd"] == nil {
            placedLayerID = PSDSmartObjects.placedIdentifier(in: descriptor).flatMap(UUID.init(uuidString:))
          }
        case "PlLd": break
        case "artb", "artd", "abdd": _ = try PSDArtboards.layer(content,depth:pixelDepth)
        case "lyid", "lnsr", "lclr", "shmd", "fxrp", "lyvr": break
        case "clbl", "infx", "lmgm", "vmgm":
          guard content.count == 4, content.dropFirst().allSatisfy({ $0 == 0 }), content[0] <= 1
          else {
            throw CraftError.invalid("Invalid PSD blending flag.")
          }
        case "knko":
          guard content.count == 4, content[0] <= 2, content.dropFirst().allSatisfy({ $0 == 0 }) else {
            throw CraftError.invalid("Invalid PSD knockout blending mode.")
          }
        case "lfx2", "lmfx", "lrFX":
          break // Resolve precedence after collecting all effect records.
        case "iOpa":
          guard content.count == 4, content.dropFirst().allSatisfy({ $0 == 0 }) else { throw CraftError.invalid("Invalid PSD fill opacity.") }
        case fillVariationTag:
          guard (1...fillVariationTagLimit).contains(content.count) else {
            throw CraftError.invalid("The Generative Fill variation record exceeds its storage budget.")
          }
        case fillContextTag:
          guard (1...ReferenceInpainting.Context.maximumBytes).contains(content.count) else {
            throw CraftError.invalid("The saved Generative Fill context exceeds its storage budget.")
          }
        case SmartObjectIO.backgroundArtworkTag:
          guard content == Data([1]) else { throw CraftError.invalid("Invalid background artwork record.") }
        case Harmonize.tag:
          guard content.count == 2, content.first == 1, let role = content.last, role <= 6 else {
            throw CraftError.invalid("Invalid Harmonize layer record.")
          }
        default:
          throw CraftError.unsupported(
            "PSD layer '\(layerName)' contains unported data '\(tag)' (for example type, effects, groups or smart objects). Import cancelled to preserve its contents."
          )
        }
      }
      if extra.remaining > 0 {
        guard try extra.consumePadding(0) else {
          throw CraftError.invalid("Invalid layer padding.")
        }
      }
      let style = try PSDLayerStyles.readLayerTags(tags, globalAngle: styleGlobalAngle,
        globalAltitude: importedLight?.altitude ?? 30)
      let boardTags = PSDArtboards.keys.filter { tags[$0] != nil }
      guard boardTags.count<=1,boardTags.isEmpty || section==1 || section==2 else {
        throw CraftError.invalid("Artboard metadata requires one group header.")
      }
      guard
        section != 0
          || (key != "pass"
            && (tags["vscg"] != nil || tags["SoCo"] != nil || tags["PtFl"] != nil || tags["GdFl"] != nil
              || tags["clrL"] != nil || PSDClassicAdjustment.keys.contains(where: { tags[$0] != nil })
              || tags["levl"] != nil
              || tags["curv"] != nil
              || tags["hue2"] != nil || tags["blnc"] != nil || tags["thrs"] != nil
              || tags["post"] != nil || tags["nvrt"] != nil || tags["grdm"] != nil
              || (flags & 16 == 0 && ids.isSuperset(of: Set(0..<colorChannels)))))
      else {
        throw CraftError.unsupported("Unsupported non-raster PSD layer.")
      }
      let contentBlocks = [
        "vscg", "clrL", "vibA", "blwh", "phfl", "mixr", "selc", "expA", "SoCo", "PtFl", "GdFl", "levl", "curv", "hue2", "blnc", "thrs", "post", "nvrt", "grdm",
      ]
      .filter {
        tags[$0] != nil
      }
      guard section == 0 || contentBlocks.isEmpty, contentBlocks.count <= 1
      else {
        throw CraftError.invalid("Conflicting PSD layer content blocks.")
      }
      if emptyFillPreview {
        let fillTags = ["SoCo", "GdFl", "PtFl"]
        guard section == 0, contentBlocks.count == 1, fillTags.contains(contentBlocks[0]),
          !PSDLiveShape.hasDefinition(tags), channelInfo.allSatisfy({ $0.0 < -1 || $0.1 == 2 })
        else { throw CraftError.invalid("Invalid PSD layer bounds.") }
      }
      guard !(tags["vmsk"] != nil && tags["vsms"] != nil) else {
        throw CraftError.invalid("Duplicate PSD vector masks.")
      }
      if mask != nil && !ids.contains(-2) && !ids.contains(-3)
        && tags["vmsk"] == nil && tags["vsms"] == nil
      {
        throw CraftError.invalid("PSD mask metadata without a mask.")
      }
      records.append(
        Record(
          name: layerName, x: left, y: top, w: w, h: h, channels: channelInfo,
          blend: BlendMode.allCases[keys.firstIndex(of: sectionBlend) ?? 0], opacity: opacity,
          visible: flags & 2 == 0,
          protection: protection, mask: mask, blendIf: blendIf, tags: tags, style: style, section: section,
          passThrough: sectionBlend == "pass", clipped: clipping == 1, placedLayerID: placedLayerID))
    }
    let embeddedFiles = try PSDSmartObjects.files(doc,
      readers: PSDSmartObjects.linkKeys.compactMap { linkViews[$0] }, paging: paging)
    let filterMasks = try PSDSmartFilters.masks(in:doc,readers:["FEid","FXid"].compactMap {filterCacheViews[$0]},paging:paging)
    var layers: [Layer] = []
    var placedIndices: [Int] = []
    var placedLayerIDs = Set<UUID>()
    var groupStack: [UUID] = []
    var linkInput=try PSDLayerLinks.Input(resourceBlocks,records:records.count),linkDividerFlags:[UUID:UInt8]=[:]
    for (recordIndex,record) in records.enumerated() {
      var planes: [Int: PSDChannelReader] = [:]
      let channelIDs = Set(record.channels.map { $0.0 })
      for (id, length) in record.channels {
        if id == -2 || id == -3 {
          guard let metadata = record.mask else {
            throw CraftError.invalid("Missing PSD mask record.")
          }
          let (b, _) = try metadata.selected(id)
          if let paging,colorMode == .rgb {try paging.admitRaster(bytes:storageBytes(width:max(1,b.width),height:max(1,b.height)))}
          else {decodedBudget += storageBytes(width: max(1, b.width), height: max(1, b.height))}
          guard decodedBudget <= 512 * 1024 * 1024 else {
            throw CraftError.invalid("PSD masks exceed the memory budget.")
          }
          let source = try info.view(length)
          if b.empty {
            let bytes = try source.data
            guard bytes == Data([0, 0]) || bytes == Data([0, 1]) else {
              throw CraftError.invalid("Invalid empty mask channel.")
            }
          } else {
            planes[id] = try PSDChannelReader(
              source, width: b.width, height: b.height, depth: depth, format: format)
          }
        } else if record.w == 0 {
          let bytes = try info.bytes(length)
          guard bytes == Data([0, 0]) || bytes == Data([0, 1]) else {
            throw CraftError.invalid("Invalid empty PSD layer channel.")
          }
        } else {
          planes[id] = try PSDChannelReader(
            info.view(length), width: record.w, height: record.h, depth: depth, format: format)
        }
      }
      if record.section == 3 {
        guard groupStack.count < 32, record.mask == nil else {
          throw CraftError.invalid("Invalid or excessive PSD group nesting.")
        }
        try planes.values.forEach { try $0.discardRemaining() }
        guard linkInput.groups[recordIndex]==0 else{throw CraftError.unsupported("Linked group-divider records require Photoshop boundary-link qualification.")}
        let group=UUID();groupStack.append(group);if linkInput.present{linkDividerFlags[group]=linkInput.flags[recordIndex]}
        continue
      }
      let hasLiveShape = PSDLiveShape.hasDefinition(record.tags)
      let generatedFill = !hasLiveShape && (record.tags["SoCo"] != nil || record.tags["PtFl"] != nil)
      guard
        record.section != 0 || generatedFill
          || record.tags["GdFl"] != nil
          || record.tags["clrL"] != nil || PSDClassicAdjustment.keys.contains(where: { record.tags[$0] != nil })
          || record.tags["levl"] != nil
          || record.tags["curv"] != nil || record.tags["hue2"] != nil || record.tags["blnc"] != nil
          || record.tags["thrs"] != nil || record.tags["post"] != nil || record.tags["nvrt"] != nil || record.tags["grdm"] != nil
          || (0..<colorChannels).allSatisfy({ channelIDs.contains($0) })
      else {
        throw CraftError.invalid("Missing document color plane.")
      }
      var native: NativeModeRaster?
      if let descriptor = doc.modeDescriptor, record.section == 0 {
        native = try NativeModeRaster(width: max(1, record.w), height: max(1, record.h), mode: colorMode,
          depth: pixelDepth, profile: descriptor.profile, intent: descriptor.intent)
      }
      var surface = try Surface(
        width: native == nil ? max(1, record.w) : 1, height: native == nil ? max(1, record.h) : 1, depth: pixelDepth,
        colorEncoding: depth == 32 ? .linearRGB : .sRGB)
      let rasterRows = record.section == 0 && !generatedFill
        && record.tags["GdFl"] == nil
        && record.tags["clrL"] == nil && !PSDClassicAdjustment.keys.contains(where: { record.tags[$0] != nil })
        && record.tags["levl"] == nil
        && record.tags["curv"] == nil && record.tags["hue2"] == nil && record.tags["blnc"] == nil
        && record.tags["thrs"] == nil && record.tags["post"] == nil && record.tags["nvrt"] == nil && record.tags["grdm"] == nil
        ? record.h : 0
      if let paging,let descriptor=doc.modeDescriptor,native != nil,rasterRows>0 {
        native=try PSDModePaging.layer(width:record.w,height:record.h,depth:pixelDepth,
          descriptor:descriptor,planes:planes,context:paging)
      }
      if let paging,native == nil,rasterRows > 0 {
        var channels = (0..<3).map { planes[$0]! }
        if let alpha = planes[-1] { channels.append(alpha) }
        // Embedded RGB sources already composite in pages at this size.
        // Preserve implicit samples so aligned Smart Objects can stay sparse.
        if record.w > SmartObjectIO.maximumCanvasPixels / record.h {
          surface = try PSDRasterPaging.sparseLayer(width: record.w, height: record.h,
            depth: pixelDepth, channels: channels, context: paging)
        } else {
          surface = try PSDRasterPaging.layer(width: record.w, height: record.h, depth: pixelDepth,
            components: channels.count, context: paging) { _ in try channels.map { try $0.nextRow() } }
        }
      }
      for y in 0..<(paging != nil ? 0:rasterRows)
      {
        if native != nil {
          let rows = try (0..<colorChannels).map { try planes[$0]!.nextRow() }
          let alpha = try planes[-1]?.nextRow()
          for x in 0..<record.w {
            for c in 0..<colorChannels {
              let value = try PSDChannelCodec.sample(rows[c], x, depth: depth)
              try native!.set(PSDModeStorage.sample(value, mode: colorMode, component: c), component: c, index: y * record.w + x)
            }
            try native!.set(alpha.map { try PSDChannelCodec.sample($0, x, depth: depth) } ?? 1,
              component: colorChannels, index: y * record.w + x)
          }
          continue
        }
        let red = try planes[0]!.nextRow()
        let green = try planes[1]!.nextRow()
        let blue = try planes[2]!.nextRow()
        let alpha = try planes[-1]?.nextRow()
        for x in 0..<record.w {
          let i = x
          let sample = try Pixel(
            PSDChannelCodec.sample(red, i, depth: depth),
            PSDChannelCodec.sample(green, i, depth: depth),
            PSDChannelCodec.sample(blue, i, depth: depth),
            alpha.map { try PSDChannelCodec.sample($0, i, depth: depth) } ?? 1)
          if depth == 32 {
            surface.setLinearPixel(x: x, y: y, sample)
          } else {
            surface.setPixel(x: x, y: y, sample)
          }
        }
      }
      // Samples already use the retained document profile; masks are uncoloured.
      if let native { surface = try native.surface(backing:paging?.backing) }
      var layer = Layer(name: record.name, content: .raster(surface))
      if record.section == 0, let id = record.placedLayerID, placedLayerIDs.insert(id).inserted {
        layer.id = id
      }
      layer.nativeMode = native
      if let data = record.tags["GdFl"] {
        layer.content = .gradientFill(try PSDGradientFill.read(data))
      }
      if !hasLiveShape, let data = record.tags["PtFl"] {
        layer.content = .patternFill(try PSDPatternFill.read(data).fill)
      }
      if let levels = record.tags["levl"] {
        layer.content = .adjustment(.levels(try PSDLevels.read(levels)))
      }
      if let curves = record.tags["curv"] {
        layer.content = .adjustment(.curves(try PSDCurves.read(curves)))
      }
      if let settings = record.tags["hue2"] {
        layer.content = .adjustment(.hueSaturation(try PSDHueSaturation.read(settings)))
      }
      for kind in TonalStepsAdjustment.Kind.allCases {
        if let settings = record.tags[PSDTonalSteps.key(kind)] {
          layer.content = .adjustment(.tonalSteps(try PSDTonalSteps.read(settings, kind: kind)))
        }
      }
      if record.tags["nvrt"] != nil {
        layer.content = .adjustment(.invert)
      }
      if let settings = record.tags["grdm"] {
        layer.content = .adjustment(.gradientMap(try PSDGradientMap.read(settings)))
      }
      if let data = record.tags["clrL"] { layer.content = .adjustment(.colorLookup(try PSDColorLookup.read(data))) }
      for key in PSDClassicAdjustment.keys {
        if let data = record.tags[key] { layer.content = .adjustment(try PSDColorVibrance.readAdjustment(data, key: key)) }
      }
      if let settings = record.tags["blnc"] {
        layer.content = .adjustment(.colorBalance(try PSDColorBalance.read(settings)))
      }
      if hasLiveShape {
        let shape = try PSDLiveShape.read(record.tags, x: record.x, y: record.y, cache: surface, document: doc)
        layer.content = .shape(shape)
      } else if let tag = ["vowv", "vogk", "vstk", "sn2P"].first(where: { key in
        guard let value = record.tags[key] else { return false }
        let isMaskedRaster = rasterRows > 0 && (record.tags["vmsk"] != nil || record.tags["vsms"] != nil)
        return key != "vogk" || !isMaskedRaster || !PSDLiveShape.hasInvalidatedMaskOrigin(value)
      }) {
        throw CraftError.unsupported("Photoshop live shape block '\(tag)' requires a supported vector content generator.")
      } else if let fill = record.tags["SoCo"] {
        // RGB fill components use the document profile; RGB/32 uses linear light.
        let sample = try Surface(width: 1, height: 1, depth: .f32, fill: PSDSolidColor.read(fill))
        layer.content = .fill(
          try sample.interpretingSamples(as: depth == 32 ? .linearRGB : .sRGB).pixel(x: 0, y: 0))
      }
      if record.section == 1 || record.section == 2 {
        guard let id = groupStack.popLast() else {
          throw CraftError.invalid("Unbalanced PSD group divider.")
        }
        layer.id = id
        layer.content = .group(
          GroupContent(passThrough: record.passThrough, expanded: record.section == 1))
      }
      layer.parentID = groupStack.last
      layer.clipped = record.clipped
      layer.blendClippedAsGroup = record.tags["clbl"].map { $0[0] != 0 }
      layer.x = record.x
      layer.y = record.y
      layer.blendMode = record.blend
      layer.opacity = record.opacity
      layer.visible = record.visible
      layer.protection = record.protection
      layer.sourceTags = record.tags
      layer.sourceTags?.removeValue(forKey: Layer.emptyRasterRecordTag)
      layer.sourceTags?.removeValue(forKey: Layer.appliedMaskPaintFrameTag)
      if record.w == 0, record.h == 0, record.section == 0,
        colorMode == .rgb, native == nil, case .raster = layer.content {
        layer.content = .raster(try Surface(width: doc.width, height: doc.height, depth: pixelDepth,
          colorEncoding: depth == 32 ? .linearRGB : .sRGB))
        layer.x = 0
        layer.y = 0
        layer.retainEmptyRasterRecord()
      }
      if var style = record.style {
        if style.effects.contains(where: { $0.kind == .patternOverlay }),
           let stored = record.tags["fxrp"] {
          let point = try PSDPatternFill.referencePoint(stored)
          style.referenceOffset = PathPoint(point.x - Double(layer.x), point.y - Double(layer.y))
        }
        layer.style = style
      }
      if let fill = record.tags["iOpa"]?.first, fill != 255 {
        if layer.style == nil { layer.style = LayerStyle() }
        layer.style?.fillOpacity = Float(fill)/255
      }
      if let value = record.tags["knko"]?.first, let knockout = LayerKnockout(psdValue: value) {
        if layer.style == nil { layer.style = LayerStyle() }
        layer.style?.knockout = knockout
      }
      if let blendIf = record.blendIf {
        if layer.style == nil { layer.style = LayerStyle() }
        layer.style?.blendIf = blendIf
      }
      if let data=record.tags["brst"],colorMode == .rgb {
        if layer.style==nil{layer.style=LayerStyle()}
        layer.style?.restrictedChannels=try PSDChannelBlending.read(data)
      }
      if layer.shape == nil, let block = record.tags["vmsk"] ?? record.tags["vsms"] {
        layer.vectorMask = try PSDPaths.readMask(block, width: doc.width, height: doc.height)
        layer.vectorMask?.density = Float(record.mask?.vectorDensity ?? 255) / 255
        layer.vectorMask?.feather = record.mask?.vectorFeather ?? 0
      }
      if let metadata = record.mask, layer.vectorMask == nil {
        // Photoshop may save an empty, all-white generated mask even without a path.
        // Only this identity mask is safe to omit; nontrivial rasterized vectors still reject.
        let emptyOpaque =
          metadata.bounds.empty && metadata.background == 255
          && metadata.flags == 8 && metadata.real == nil
        var shapeCoverageCache = false
        if hasLiveShape, metadata.flags == 8, metadata.background == 0, metadata.real == nil,
           metadata.bounds.x == record.x, metadata.bounds.y == record.y,
           metadata.bounds.width == record.w, metadata.bounds.height == record.h,
           channelIDs.contains(-1), let cached = planes[-2] {
          shapeCoverageCache = try matchesShapeAlpha(cached, surface: surface, depth: depth)
        }
        guard metadata.vectorDensity == 255, metadata.vectorFeather == 0,
          metadata.flags & 8 == 0 || emptyOpaque || shapeCoverageCache
        else {
          throw CraftError.unsupported(
            "Rasterized vector-mask parameters are not yet editable in Photato.")
        }
      }
      if let metadata = record.mask,
        channelIDs.contains(-3) || (channelIDs.contains(-2) && metadata.flags & 8 == 0)
      {
        let id = channelIDs.contains(-3) ? -3 : -2
        let (b, properties) = try metadata.selected(id)
        layer.mask = try readMaskSurface(planes[id], bounds: b, depth: depth, pixelDepth: pixelDepth,
          outside: properties.outside, paging: colorMode == .rgb ? paging : nil)
        layer.maskProperties = properties
        layer.maskProperties?.transform = .translation(Double(b.x - layer.x), Double(b.y - layer.y))
        if b.width == 0 && b.height == 0 { layer.maskProperties?.psdEmptyUserMask = true }
        if id == -3, depth == 8, colorMode == .rgb, layer.group?.passThrough == true,
          let channel = planes[-2], let userMask = layer.mask, var vector = layer.vectorMask,
          vector.enabled, vector.linked, !vector.path.isEmpty, !vector.path.inverted,
          metadata.flags == 8 || metadata.flags == 24,
          !metadata.bounds.empty, let real = metadata.real, real.flags == 0,
          metadata.background == 0 || (metadata.background == 255 && real.background == 255),
          metadata.bounds.width <= Surface.maximumDensePixels / metadata.bounds.height
        {
          let crop = metadata.bounds
          let combined = try readMaskSurface(channel, bounds: crop, depth: depth, pixelDepth: pixelDepth,
            outside: Float(metadata.background) / 255, paging: paging)
          if let coverage = try uncombinedFolderVectorMask(combined, bounds: crop, vector: vector,
            user: userMask, userBounds: real.bounds, outside: real.background,
            combinedOutside: metadata.background, document: doc)
          {
            vector.importedCoverage = coverage
            layer.vectorMask = vector
          }
        } else if id == -3, depth == 8, colorMode == .rgb, rasterRows > 0,
          let channel = planes[-2], let userMask = layer.mask, var vector = layer.vectorMask,
          vector.enabled, vector.linked, !vector.path.isEmpty, !vector.path.inverted,
          let extent = try metadata.preservedVectorExtent(userMask: userMask),
          try !VectorPathGeometry.filledRegion(vector.path).inverted
        {
          let crop = metadata.bounds
          let samples = try readMaskSurface(channel, bounds: crop, depth: depth, pixelDepth: pixelDepth,
            outside: 0, paging: paging)
          vector.importedCoverage = ImportedVectorMaskCoverage(samples: samples, x: crop.x, y: crop.y,
            outside: 0, canvasWidth: doc.width, canvasHeight: doc.height, extent: extent)
          layer.vectorMask = vector
        }
      } else if colorMode == .rgb,
        rasterRows > 0 || layer.group?.passThrough == true,
        let metadata = record.mask,
        metadata.real == nil, metadata.flags == 8 || metadata.flags == 24,
        !metadata.bounds.empty, let channel = planes[-2], var vector = layer.vectorMask, !vector.path.isEmpty
      {
        // A generated -2 channel on a vector-only raster or folder stores unmodulated coverage.
        // A separate -3 channel is handled above as editable pixel-mask storage.
        let b = metadata.bounds
        let outside = Float(metadata.background) / 255
        let samples = try readMaskSurface(channel, bounds: b, depth: depth, pixelDepth: pixelDepth,
          outside: outside, paging: paging)
        vector.importedCoverage = ImportedVectorMaskCoverage(samples: samples, x: b.x, y: b.y,
          outside: outside, canvasWidth: doc.width, canvasHeight: doc.height)
        layer.vectorMask = vector
      } else if colorMode == .rgb,
        generatedFill, record.tags["SoCo"] != nil, record.mask == nil,
        record.w > 0, record.h > 0,
        let channel = planes[-1], var vector = layer.vectorMask,
        !vector.path.isEmpty, !vector.path.inverted,
        vector.path.components.contains(where: { sub in
          guard sub.knots.count >= 2 else { return false }
          for i in 0..<sub.knots.count {
            let a = sub.knots[i], b = sub.knots[(i + 1) % sub.knots.count]
            if a.outgoing != a.anchor || b.incoming != b.anchor { return true }
            if abs(a.anchor.x - b.anchor.x) > 1e-4 && abs(a.anchor.y - b.anchor.y) > 1e-4 { return true }
          }
          return false
        })
      {
        // Photoshop stores exact antialiased rasterized vector-mask coverage for non-axis-aligned
        // Solid Color fill layers without a separate mask record in channel -1 (layer transparency).
        let b = PSDMaskRecord.Bounds(x: record.x, y: record.y, width: record.w, height: record.h)
        let samples = try readMaskSurface(channel, bounds: b, depth: depth, pixelDepth: pixelDepth,
          outside: 0, paging: paging)
        vector.importedCoverage = ImportedVectorMaskCoverage(samples: samples, x: b.x, y: b.y,
          outside: 0, canvasWidth: doc.width, canvasHeight: doc.height)
        layer.vectorMask = vector
      }
      try planes.values.forEach { try $0.discardRemaining() }
      try PSDPatternFill.importPlacement(&layer, width: doc.width, height: doc.height)
      let placed = record.tags["SoLd"] != nil || record.tags["SoLE"] != nil || record.tags["PlLd"] != nil
      if placed {
        placedIndices.append(layers.count)
      } else {
        try PSDText.restore(&layer, in: doc)
      }
      let recognizesBackground = colorMode == .rgb || (tiffComposite == nil
        && (usesProcessBackground || (colorMode == .grayscale && depth == 32)))
      if layers.isEmpty,recognizesBackground,!placed,layer.parentID==nil,!layer.isClipped,layer.x==0,layer.y==0,layer.opacity==1,layer.blendMode == .normal,
        layer.mask==nil,layer.vectorMask==nil,layer.style==nil,layer.smartObject==nil,layer.protection.locksTransparency,
        !record.channels.contains(where:{$0.0 == -1}),case .raster(let pixels)=layer.content,pixels.width==doc.width,pixels.height==doc.height,try pixels.isOpaque() {
        layer.background=true
      }
      linkInput.apply(recordIndex,to:&layer)
      if let flag=linkDividerFlags[layer.id]{layer.sourceTags?["PhLF"]=Data([flag])}
      layers.append(layer)
    }
    guard groupStack.isEmpty else { throw CraftError.invalid("Unclosed PSD layer group.") }
    // Photoshop records and the engine both store layers bottom-to-top.
    doc.layers = layers
    LayerLinks.prune(in:&doc)
    doc.activeLayerID = doc.layers.last?.id
    let deferred = DeferredPlacedLayers(indices: placedIndices, sources: embeddedFiles, filterMasks: filterMasks)
    if info.remaining > 0 {
      guard try info.consumePadding(0) else {
        throw CraftError.invalid("Unexpected layer channel tail.")
      }
    }
    // TIFF supplies its separately decoded composite. The adapter contains only
    // PSD metadata/layers; never invent a merged cache or skip unconsumed bytes.
    if let tiffComposite {
      guard r.remaining == 0, tiffComposite.width == width, tiffComposite.height == height,
        tiffComposite.depth == pixelDepth else {
        throw CraftError.invalid("TIFF composite and Photoshop layers disagree.")
      }
      if count == 0 {
        var layer = Layer(name: "Background", content: .raster(tiffComposite))
        layer.nativeMode = tiffNativeComposite
        doc.layers = [layer]; doc.activeLayerID = layer.id
      }
      return DecodedDocument(document: doc, placedLayers: deferred)
    }
    let realMergedImage = PSDImageResources.hasRealMergedData(resourceBlocks)
    let hasNoMergedImage = realMergedImage == false
    if hasNoMergedImage, count == 0 {
      throw CraftError.unsupported("This Photoshop file has neither a real merged image nor decoded layers.")
    }
    if hasNoMergedImage, auxiliaryCount == 0 {
      // An unused placeholder may be followed by embedded PSB backing capacity.
      // Saved auxiliary planes, when present, require a validated channel stream.
      _ = try r.view(r.remaining)
      return DecodedDocument(document: doc, placedLayers: deferred, readArtboards: true)
    }
    // Validate unused merged caches row-by-row, including checksum/end/trailing
    // bytes. Flattened inputs stream their planar samples into the final tiles.
    let mergedSource = try r.view(r.remaining)
    let merged = try PSDChannelReader(
      mergedSource, width: width, height: height, depth: depth, channels: channels, format: format)
    if count == 0, let descriptor = doc.modeDescriptor {
      if let paging {
        try paging.admitRaster(bytes:storageBytes(width:width,height:height))
        let native=try PSDModePaging.merged(width:width,height:height,depth:pixelDepth,descriptor:descriptor,
          imageChannels:imageChannels,transparency:mergedTransparency,reader:merged,context:paging)
        var layer = Layer(name: "Background", content: .raster(try native.surface(backing: paging.backing)))
        layer.nativeMode = native
        if usesProcessBackground && !mergedTransparency { layer.background = true }
        doc.layers = [layer]; doc.activeLayerID = layer.id
      } else {
      let cost = storageBytes(width: width, height: height) + width * height * (colorChannels + 1) * (depth / 8)
      guard cost <= 512 * 1024 * 1024 else { throw CraftError.invalid("PSD mode pixels exceed the memory budget.") }
      var native = try NativeModeRaster(width: width, height: height, mode: colorMode, depth: pixelDepth,
        profile: descriptor.profile, intent: descriptor.intent)
      for channel in 0..<imageChannels {
        for y in 0..<height {
          let row = try merged.nextRow()
          for x in 0..<width {
            let value = try PSDChannelCodec.sample(row, x, depth: depth)
            try native.set(PSDModeStorage.sample(value, mode: colorMode, component: channel), component: channel, index: y * width + x)
          }
        }
      }
      if imageChannels == colorChannels {
        for i in 0..<width * height { if i % 4096 == 0 { try Task.checkCancellation() }; try native.set(1, component: colorChannels, index: i) }
      } else if mergedTransparency, colorMode == .grayscale {
        for i in 0..<width * height {
          if i % 4096 == 0 { try Task.checkCancellation() }
          let value = native.value(component: 0, index: i), alpha = native.value(component: colorChannels, index: i)
          let p = PSDMergedSample.decode(Pixel(value, value, value, alpha))
          try native.set(p.r, component: 0, index: i)
        }
      }
      var layer = Layer(name: "Background", content: .raster(try native.surface()))
      layer.nativeMode = native
      if usesProcessBackground && !mergedTransparency { layer.background = true }
      doc.layers = [layer]; doc.activeLayerID = layer.id
      }
    } else if count == 0,let paging {
      try paging.admitRaster(bytes:storageBytes(width:width,height:height))
      let surface: Surface
      if width > Surface.maximumDensePixels / height, merged.hasSeekableRows {
        let channels = try merged.detachSeekablePlanes(count: imageChannels, height: height)
        surface = try PSDRasterPaging.sparseLayer(width: width, height: height, depth: pixelDepth,
          channels: channels, context: paging, mergedTransparency: mergedTransparency)
      } else {
        surface = try PSDRasterPaging.merged(width: width, height: height, depth: pixelDepth, components: imageChannels,
          transparency: mergedTransparency, context: paging, reader: merged)
      }
      let layer = Layer(name: "Background", content: .raster(surface))
      doc.layers = [layer]
      doc.activeLayerID = layer.id
    } else if count == 0 {
      guard storageBytes(width: width, height: height) <= 512 * 1024 * 1024 else {
        throw CraftError.invalid("PSD pixels exceed the memory budget.")
      }
      var surface = try Surface(
        width: width, height: height, depth: pixelDepth, fill: Pixel(0, 0, 0, 1),
        colorEncoding: depth == 32 ? .linearRGB : .sRGB)
      for channel in 0..<imageChannels {
        for y in 0..<height {
          let row = try merged.nextRow()
          for x in 0..<width {
            let value = try PSDChannelCodec.sample(row, x, depth: depth)
            var sample =
              depth == 32
              ? surface.linearPixel(x: x, y: y) : surface.pixel(x: x, y: y)
            switch channel {
            case 0: sample.r = value
            case 1: sample.g = value
            case 2: sample.b = value
            default:
              sample.a = value
              if mergedTransparency { sample = PSDMergedSample.decode(sample) }
            }
            if depth == 32 {
              surface.setLinearPixel(x: x, y: y, sample)
            } else {
              surface.setPixel(x: x, y: y, sample)
            }
          }
        }
      }
      // Samples already use the retained document profile; masks are uncoloured.
      let layer = Layer(name: "Background", content: .raster(surface))
      doc.layers = [layer]
      doc.activeLayerID = layer.id
    }
    var storedPreview: DeferredStoredRGB32Preview?
    if !hasNoMergedImage, depth == 8, colorMode == .rgb, placedIndices.isEmpty {
      try retainMergedSelectionMask(merged, hasAlpha: mergedTransparency, document: &doc, paging: paging,
        remainingHeapBytes: max(0, 512 * 1024 * 1024 - decodedBudget))
    } else if realMergedImage == true, depth == 32, colorMode == .rgb,
      placedIndices.isEmpty {
      let remaining = max(0, 512 * 1024 * 1024 - decodedBudget)
      if let layout = storedRGB32PreviewLayout(doc) {
        // Keep a view of the original channel stream. Verify the saved samples
        // after the container decoder's large frame is off the worker stack.
        storedPreview = DeferredStoredRGB32Preview(layout: layout, source: mergedSource, channels: channels,
          hasAlpha: mergedTransparency, format: format, remainingHeapBytes: remaining)
      } else {
        try retainMergedRGB32VectorCoverage(merged, hasAlpha: mergedTransparency, document: &doc,
          remainingHeapBytes: remaining)
      }
    }
    // Preserve saved auxiliary planes after validating the remaining merged rows.
    try merged.discardRows(merged.remainingRows - auxiliaryCount * height)
    let namedTransparency = tiffComposite == nil && mergedTransparency
      && PSDAuxiliaryChannels.hasNamedTransparency(resourceBlocks, savedCount: auxiliaryCount)
    try PSDAuxiliaryChannels.read(merged, first: imageChannels, count: auxiliaryCount,
      blocks: resourceBlocks, document: &doc, paging: paging, leadingTransparency: namedTransparency)
    try merged.discardRemaining()
    return DecodedDocument(document: doc, placedLayers: deferred, readArtboards: true,
      storedRGB32Preview: storedPreview)
  }
  private struct MergedRGB32Raster {
    let index: Int
    let layer: Layer
    let raster: Surface
    let footprint: IntRect

    func overlaps(_ other: Self) -> Bool {
      footprint.x < other.footprint.x + other.footprint.width
        && other.footprint.x < footprint.x + footprint.width
        && footprint.y < other.footprint.y + other.footprint.height
        && other.footprint.y < footprint.y + footprint.height
    }
  }

  private static func mergedRGB32Rasters(in document: CraftDocument) -> [MergedRGB32Raster] {
    guard document.colorMode == .rgb, document.depth == .f32,
      document.width <= Surface.maximumDensePixels / document.height,
      !PSDArtboards.keys.contains(where: { document.sourceMetadata?["psdGlobal_" + $0] != nil })
    else { return [] }

    var visible: [MergedRGB32Raster] = []
    for (index, layer) in document.layers.enumerated() where layer.visible && layer.opacity > 0 {
      guard layer.blendMode == .normal, !layer.isClipped, layer.parentID == nil, layer.style == nil,
        layer.affine == nil, layer.warp == nil, layer.smartObject == nil, layer.smartFilters == nil,
        layer.shape == nil, layer.sourceProjection == nil, layer.video == nil,
        !PSDArtboards.keys.contains(where: { layer.sourceTags?[$0] != nil }),
        case .raster(let raster) = layer.content
      else { return [] }
      let footprint = IntRect(x: layer.x, y: layer.y, width: raster.width, height: raster.height)
        .clipped(toWidth: document.width, height: document.height)
      if footprint.width > 0, footprint.height > 0 {
        visible.append(MergedRGB32Raster(index: index, layer: layer, raster: raster, footprint: footprint))
      }
    }

    return visible
  }

  private static func recoverableRGB32Vector(of raster: MergedRGB32Raster) -> VectorMask? {
    guard raster.layer.mask == nil, let vector = raster.layer.vectorMask,
      vector.enabled, vector.density == 1, vector.feather == 0,
      vector.path.components.contains(where: { component in
        component.closed && component.knots.contains { $0.anchor != $0.incoming || $0.anchor != $0.outgoing }
      })
    else { return nil }
    return vector
  }

  /// Inside an isolated raster's footprint, no other visible layer can
  /// contribute to the merged alpha used to recover its vector coverage.
  private static func mergedRGB32VectorSources(in document: CraftDocument)
    -> [(source: MergedRGB32Raster, vector: VectorMask, validation: IntRect)]
  {
    let visible = mergedRGB32Rasters(in: document)
    return visible.compactMap { source in
      guard let vector = recoverableRGB32Vector(of: source),
        !visible.contains(where: { $0.index != source.index && source.overlaps($0) })
      else { return nil }
      let validation = visible.count == 1
        ? IntRect(x: 0, y: 0, width: document.width, height: document.height) : source.footprint
      return (source, vector, validation)
    }
  }

  private struct MergedRGB32VectorRecovery {
    let source: MergedRGB32Raster
    let vector: VectorMask
    let validation: IntRect
    let bounds: IntRect
    let outside: Float
    let opacity: Float
    let opaque: Bool
    let witness: [UInt8]
    var incomplete: Bool
    var observedSamples = false
    var valid = true
    var samples: Surface

    init?(source: MergedRGB32Raster, vector: VectorMask, validation: IntRect, remainingHeapBytes: inout Int) throws {
      let region = try VectorPathGeometry.filledRegion(vector.path)
      let outline = region.path.boundingBoxOfPath
      guard !outline.isNull, !outline.isEmpty else { return nil }
      let fullLeft = Int(floor(outline.minX)), fullTop = Int(floor(outline.minY))
      let fullRight = Int(ceil(outline.maxX)), fullBottom = Int(ceil(outline.maxY))
      let observed = source.footprint
      let left = max(fullLeft, observed.x), top = max(fullTop, observed.y)
      let right = min(fullRight, observed.x + observed.width)
      let bottom = min(fullBottom, observed.y + observed.height)
      let width = right - left, height = bottom - top
      guard width > 0, height > 0 else { return nil }
      let stride = width + 2
      let required = PSDCodec.storageBytes(width: width, height: height) + 2 * stride * (height + 2)
      guard required <= remainingHeapBytes else { return nil }
      let outside: Float = region.inverted ? 1 : 0
      let opacity = RGB32NormalRenderer.expandedOpacity(source.layer.opacity, opaque: false)
      guard opacity > 0 else { return nil }

      self.source = source
      self.vector = vector
      self.validation = validation
      self.bounds = IntRect(x: left, y: top, width: width, height: height)
      self.outside = outside
      self.opacity = opacity
      self.opaque = try source.raster.isOpaque()
      self.witness = try VectorRasterizer.coverageBytes(region, width: stride, height: height + 2,
        origin: PathPoint(Double(left - 1), Double(top - 1)))
      self.incomplete = left != fullLeft || top != fullTop || right != fullRight || bottom != fullBottom
      self.samples = try Surface(width: width, height: height, depth: .f32, fill: Pixel(outside, outside, outside))
      remainingHeapBytes -= required
    }

    private func witnessByte(_ x: Int, _ y: Int) -> UInt8 {
      witness[(y + 1) * (bounds.width + 2) + x + 1]
    }

    private func awayFromEdge(_ value: UInt8, x: Int, y: Int) -> Bool {
      (value == 0 || value == 255) && (-1...1).allSatisfy { dy in
        (-1...1).allSatisfy { dx in witnessByte(x + dx, y + dy) == value }
      }
    }

    func possibleBytes(x: Int, y: Int, sourceAlpha: Float) -> ClosedRange<Int> {
      let exterior = outside == 0 ? 0 : 255
      guard bounds.contains(x, y) else { return exterior...exterior }
      let localX = x - bounds.x, localY = y - bounds.y
      let approximate = witnessByte(localX, localY)
      if awayFromEdge(approximate, x: localX, y: localY) || sourceAlpha == 0 {
        let value = Int(approximate)
        return value...value
      }
      return 0...255
    }

    mutating func record(_ byte: Int?, x: Int, y: Int, sourceAlpha: Float) {
      guard bounds.contains(x, y) else { return }
      let localX = x - bounds.x, localY = y - bounds.y
      let approximate = witnessByte(localX, localY)
      guard let byte, sourceAlpha > 0 || awayFromEdge(approximate, x: localX, y: localY) else {
        samples.setPixel(x: localX, y: localY, .clear)
        incomplete = true
        return
      }
      observedSamples = observedSamples || sourceAlpha > 0
      let coverage = Float(byte) * (Float(1) / 255)
      if coverage != outside {
        samples.setPixel(x: localX, y: localY, Pixel(coverage, coverage, coverage))
      }
    }

    mutating func read(_ row: [UInt8], y: Int) throws {
      guard valid, y >= validation.y, y - validation.y < validation.height else { return }
      let byteToFloat = Float(1) / 255
      for x in validation.x..<(validation.x + validation.width) {
        let alpha = try PSDChannelCodec.sample(row, x, depth: 32)
        let sourceAlpha: Float = if !source.footprint.contains(x, y) { 0 }
          else if opaque { 1 }
          else { unit(source.raster.linearPixel(x: x - source.layer.x, y: y - source.layer.y).a) }
        if !bounds.contains(x, y) {
          guard alpha == (sourceAlpha * outside) * opacity else { valid = false; return }
          continue
        }
        let localX = x - bounds.x, localY = y - bounds.y
        let approximate = witnessByte(localX, localY)
        let byte: UInt8
        if sourceAlpha == 0 {
          // Fully transparent source pixels only prove coverage away from an edge.
          guard alpha == 0 else { valid = false; return }
          guard awayFromEdge(approximate, x: localX, y: localY) else {
            samples.setPixel(x: localX, y: localY, .clear)
            incomplete = true
            continue
          }
          byte = approximate
        } else {
          guard (0...1).contains(alpha) else { valid = false; return }
          let scaled = Double(alpha) * 255 / (Double(sourceAlpha) * Double(opacity))
          guard scaled < 255.5 else { valid = false; return }
          byte = UInt8(scaled.rounded())
          func render(_ candidate: UInt8) -> Float { (sourceAlpha * (Float(candidate) * byteToFloat)) * opacity }
          // Do not recover a byte unless the saved alpha uniquely identifies it.
          guard alpha.bitPattern == render(byte).bitPattern,
            byte == 0 || render(byte - 1) != alpha,
            byte == 255 || render(byte + 1) != alpha,
            byte == approximate || !awayFromEdge(approximate, x: localX, y: localY)
          else { valid = false; return }
          observedSamples = true
        }
        let coverage = Float(byte) * byteToFloat
        if coverage != outside {
          samples.setPixel(x: localX, y: localY, Pixel(coverage, coverage, coverage))
        }
      }
    }

    func recovered(canvasWidth: Int, canvasHeight: Int) -> VectorMask? {
      guard valid, observedSamples else { return nil }
      var mask = vector
      mask.importedCoverage = .init(samples: samples, x: bounds.x, y: bounds.y, outside: outside,
        canvasWidth: canvasWidth, canvasHeight: canvasHeight, extent: incomplete ? .cropped : nil)
      return mask
    }
  }

  private struct MergedRGB32RasterPair {
    let back: MergedRGB32Raster
    let front: MergedRGB32Raster
    let backMask: VectorMask?
    let frontMask: VectorMask?

    init?(in document: CraftDocument) {
      let rasters = PSDCodec.mergedRGB32Rasters(in: document)
      guard rasters.count == 2, rasters[0].overlaps(rasters[1]),
        rasters.allSatisfy({ $0.layer.mask == nil })
      else { return nil }
      back = rasters[0]
      front = rasters[1]
      backMask = PSDCodec.recoverableRGB32Vector(of: back)
      frontMask = PSDCodec.recoverableRGB32Vector(of: front)
      guard backMask != nil || frontMask != nil,
        backMask != nil || back.layer.vectorMask == nil,
        frontMask != nil || front.layer.vectorMask == nil
      else { return nil }
    }

    func previewLayers(in document: CraftDocument, preserveMeasuredPreview: Bool) -> [UUID] {
      let masked = [(back, backMask), (front, frontMask)].compactMap { raster, mask in
        mask.map { (raster.layer.id, $0.savedCoverage(in: document)) }
      }
      guard masked.allSatisfy({ $0.1 != nil }),
        preserveMeasuredPreview || masked.contains(where: { $0.1?.hasPartialRGB32Samples == true })
      else { return [] }
      return masked.map(\.0)
    }
  }

  private static func sourcePixel(_ source: MergedRGB32Raster, x: Int, y: Int) -> Pixel {
    guard source.footprint.contains(x, y) else { return .clear }
    return source.raster.linearPixel(x: x - source.layer.x, y: y - source.layer.y)
  }

  private struct RGB32PreviewEncoding {
    struct Composition: Hashable {
      let arithmetic: RGB32NormalRenderer.Arithmetic
      let whitePadding: Bool
    }

    let composition: Composition
    let whiteMatte: Bool
    var arithmetic: RGB32NormalRenderer.Arithmetic { composition.arithmetic }
  }

  private static func matchingRGB32Coverage(
    backdrop: Pixel, foreground: Pixel, backOpacity: Float, frontOpacity: Float,
    back: ClosedRange<Int>, front: ClosedRange<Int>, expected: Pixel, opaque: Bool, encoding: RGB32PreviewEncoding
  ) -> (back: Int?, front: Int?)? {
    let reciprocal = Float(1) / 255
    var match: (back: Int?, front: Int?)?
    var b = backdrop, f = foreground
    for i in back {
      b.a = (unit(backdrop.a) * (Float(i) * reciprocal)) * backOpacity
      for j in front {
        f.a = (unit(foreground.a) * (Float(j) * reciprocal)) * frontOpacity
        let alpha = opaque ? 1 : RGB32NormalRenderer.multiplyAdd(-b.a, f.a, to: f.a + b.a, arithmetic: encoding.arithmetic)
        guard alpha.bitPattern == expected.a.bitPattern,
          let blended = try? RGB32NormalRenderer.blend(b, f, opaque: opaque, arithmetic: encoding.arithmetic)
        else { continue }
        let output = PSDMergedSample.encodeLinear(blended, transparency: encoding.whiteMatte)
        guard output.r.bitPattern == expected.r.bitPattern, output.g.bitPattern == expected.g.bitPattern,
          output.b.bitPattern == expected.b.bitPattern
        else { continue }
        if let previous = match {
          match = (previous.back == i ? i : nil, previous.front == j ? j : nil)
          if match?.back == nil && match?.front == nil { return match }
        } else {
          match = (i, j)
        }
      }
    }
    return match
  }

  private static let opaqueRGB32PreviewMatteKey = "psdOpaqueRGB32PreviewMatte"

  private static func inspectMergedRGB32Preview(_ merged: PSDChannelReader,
    hasAlpha: Bool, height: Int, region: IntRect, _ visit: (Int, Int, Pixel) throws -> Bool
  ) throws -> Bool {
    let rows = region.y..<(region.y + region.height)
    let color = try merged.detachMergedRGBPlanes(height: height, rows: rows)
    if hasAlpha { try merged.discardRows(rows.lowerBound) }
    for y in rows {
      try Task.checkCancellation()
      let r = try color[0].nextRow(), g = try color[1].nextRow(), b = try color[2].nextRow()
      let a = hasAlpha ? try merged.nextRow() : nil
      for x in region.x..<(region.x + region.width) {
        let expected = try Pixel(PSDChannelCodec.sample(r, x, depth: 32), PSDChannelCodec.sample(g, x, depth: 32),
          PSDChannelCodec.sample(b, x, depth: 32), a.map { try PSDChannelCodec.sample($0, x, depth: 32) } ?? 1)
        if try !visit(x, y, expected) { return false }
      }
    }
    return true
  }

  private static func candidateRGB32Encodings(hasAlpha: Bool,
    testsWhitePadding: Bool = false
  ) -> [RGB32PreviewEncoding] {
    RGB32NormalRenderer.Arithmetic.allCases.flatMap { arithmetic in
      (testsWhitePadding ? [false, true] : [false]).flatMap { whitePadding in
        let composition = RGB32PreviewEncoding.Composition(arithmetic: arithmetic, whitePadding: whitePadding)
        return (hasAlpha ? [true] : [true, false]).map {
          RGB32PreviewEncoding(composition: composition, whiteMatte: $0)
        }
      }
    }
  }

  private static func recordRGB32PreviewEncoding(
    _ encodings: [RGB32PreviewEncoding], hasAlpha: Bool, document: inout CraftDocument
  ) {
    guard let encoding = encodings.first else { return }
    if !hasAlpha, encodings.allSatisfy({ $0.whiteMatte == encoding.whiteMatte }) {
      document.sourceMetadata?[opaqueRGB32PreviewMatteKey] = Data([encoding.whiteMatte ? 1 : 0])
    }
    if encodings.allSatisfy({ $0.arithmetic == encoding.arithmetic }) {
      document.sourceMetadata?[RGB32NormalRenderer.Arithmetic.metadataKey] = Data([encoding.arithmetic.rawValue])
    }
    if encodings.allSatisfy(\.composition.whitePadding) {
      document.sourceMetadata?[RGB32NormalRenderer.whitePaddingKey] = Data([1])
    }
  }

  /// Rasterized masks already define their exact coverage. Use those masks
  /// to verify the saved rounding convention when reopening a baked PSD/PSB.
  private static func retainStoredRGB32PairEncoding(_ merged: PSDChannelReader, hasAlpha: Bool,
    rasters: [MergedRGB32Raster], document: inout CraftDocument
  ) throws -> Bool {
    guard rasters.count == 2, rasters[0].overlaps(rasters[1]), rasters.contains(where: { $0.layer.mask != nil }),
      rasters.allSatisfy({ $0.layer.vectorMask == nil && RGB32NormalRenderer.supportsStoredPixelMask($0.layer) }),
      let region = try LayerLayout.union(rasters.map(\.footprint))
    else { return false }
    let back = rasters[0], front = rasters[1]
    let opaque = try RGB32NormalRenderer.hasOpaqueBase(back.layer, document: document)
    guard hasAlpha || opaque else { return false }
    let backMask = try LayerMaskSampler.make(layer: back.layer, document: document, pixelRegion: region)
    let frontMask = try LayerMaskSampler.make(layer: front.layer, document: document, pixelRegion: region)
    let backOpacity = RGB32NormalRenderer.expandedOpacity(back.layer.opacity, opaque: opaque)
    let frontOpacity = RGB32NormalRenderer.expandedOpacity(front.layer.opacity, opaque: opaque)
    var encodings = candidateRGB32Encodings(hasAlpha: hasAlpha)
    let verified = try inspectMergedRGB32Preview(merged, hasAlpha: hasAlpha, height: document.height, region: region) {
      x, y, expected in
      var b = sourcePixel(back, x: x, y: y), f = sourcePixel(front, x: x, y: y)
      let px = Double(x) + 0.5, py = Double(y) + 0.5
      b.a = unit(unit(b.a * (backMask?.coverage(x: px, y: py) ?? 1)) * backOpacity)
      f.a = unit(unit(f.a * (frontMask?.coverage(x: px, y: py) ?? 1)) * frontOpacity)
      encodings.removeAll { encoding in
        guard let blended = try? RGB32NormalRenderer.blend(b, f, opaque: opaque, arithmetic: encoding.arithmetic)
        else { return true }
        let observed = PSDMergedSample.encodeLinear(blended, transparency: encoding.whiteMatte)
        return observed.a.bitPattern != expected.a.bitPattern || observed.r.bitPattern != expected.r.bitPattern
          || observed.g.bitPattern != expected.g.bitPattern || observed.b.bitPattern != expected.b.bitPattern
      }
      return !encodings.isEmpty
    }
    if verified { recordRGB32PreviewEncoding(encodings, hasAlpha: hasAlpha, document: &document) }
    return true
  }

  /// The real merged RGBA pixel is evidence for both independently editable masks.
  /// Each position keeps only the bytes shared by all matching candidates.
  private static func retainMergedRGB32RasterPair(
    _ pair: MergedRGB32RasterPair, merged: PSDChannelReader, hasAlpha: Bool,
    document: inout CraftDocument, remainingHeapBytes: Int
  ) throws {
    guard pair.backMask?.importedCoverage == nil, pair.frontMask?.importedCoverage == nil,
      let region = try LayerLayout.union([pair.back.footprint, pair.front.footprint])
    else { return }
    let opaque = try RGB32NormalRenderer.hasOpaqueBase(pair.back.layer, document: document)
    guard hasAlpha || opaque else { return }
    var bytes = remainingHeapBytes
    var back = try pair.backMask.flatMap {
      try MergedRGB32VectorRecovery(source: pair.back, vector: $0, validation: pair.back.footprint, remainingHeapBytes: &bytes)
    }
    var front = try pair.frontMask.flatMap {
      try MergedRGB32VectorRecovery(source: pair.front, vector: $0, validation: pair.front.footprint, remainingHeapBytes: &bytes)
    }
    guard (back != nil) == (pair.backMask != nil), (front != nil) == (pair.frontMask != nil) else { return }

    let backOpacity = RGB32NormalRenderer.expandedOpacity(pair.back.layer.opacity, opaque: opaque)
    let frontOpacity = RGB32NormalRenderer.expandedOpacity(pair.front.layer.opacity, opaque: opaque)
    // Solid regions need one comparison per pixel. Bound additional testing
    // across uncertain edges so a large path cannot monopolize file opening.
    var remainingAlternatives = 32 * 1024 * 1024
    var encodings = candidateRGB32Encodings(hasAlpha: hasAlpha)
    let verified = try inspectMergedRGB32Preview(merged, hasAlpha: hasAlpha, height: document.height, region: region) {
      x, y, expected in
      let backdrop = sourcePixel(pair.back, x: x, y: y)
      let foreground = sourcePixel(pair.front, x: x, y: y)
      let backBytes = back?.possibleBytes(x: x, y: y, sourceAlpha: backdrop.a) ?? (255...255)
      let frontBytes = front?.possibleBytes(x: x, y: y, sourceAlpha: foreground.a) ?? (255...255)
      remainingAlternatives -= (backBytes.count * frontBytes.count - 1) * encodings.count
      guard remainingAlternatives >= 0 else { return false }
      var consensus: (back: Int?, front: Int?)?
      var index = 0
      while index < encodings.count {
        if let match = matchingRGB32Coverage(backdrop: backdrop, foreground: foreground,
          backOpacity: backOpacity, frontOpacity: frontOpacity, back: backBytes, front: frontBytes, expected: expected,
          opaque: opaque, encoding: encodings[index]) {
          if let previous = consensus {
            consensus = (previous.back == match.back ? match.back : nil,
              previous.front == match.front ? match.front : nil)
          } else {
            consensus = match
          }
          index += 1
        } else {
          encodings.remove(at: index)
        }
      }
      guard let matches = consensus else { return false }
      back?.record(matches.back, x: x, y: y, sourceAlpha: backdrop.a)
      front?.record(matches.front, x: x, y: y, sourceAlpha: foreground.a)
      return true
    }
    guard verified else { return }
    recordRGB32PreviewEncoding(encodings, hasAlpha: hasAlpha, document: &document)
    for recovery in [back, front].compactMap({ $0 }) {
      if let vector = recovery.recovered(canvasWidth: document.width, canvasHeight: document.height) {
        document.layers[recovery.source.index].vectorMask = vector
      }
    }
  }

  private static func supportsStoredRGB32NormalLayers(_ document: CraftDocument,
    allowsAlignedMaskFilters: Bool = false) -> Bool {
    document.depth == .f32 && document.colorMode == .rgb
      && !PSDArtboards.keys.contains(where: { document.sourceMetadata?["psdGlobal_" + $0] != nil })
      && document.layers.allSatisfy { layer in
        // A hidden layer cannot contribute to the saved preview used as evidence.
        guard layer.visible, layer.opacity > 0 else { return true }
        let feather = layer.effectiveMaskProperties.feather
        let alignedFilter = allowsAlignedMaskFilters && layer.mask?.depth == .f32
          && layer.maskCoordinateTransform.integralTranslation != nil
          && (feather == 0 || feather == 1 || feather == 2.5)
        guard layer.affine == nil, layer.style == nil, layer.blendMode == .normal,
          layer.smartObject == nil, layer.smartFilters == nil, layer.importedSmartAppearance == nil,
          layer.vectorMask == nil, layer.warp == nil, layer.sourceProjection == nil, layer.video == nil,
          RGB32NormalRenderer.supportsStoredPixelMask(layer) || alignedFilter,
          !PSDArtboards.keys.contains(where: { layer.sourceTags?[$0] != nil }) else { return false }
        if case .raster = layer.content { return true }
        return layer.isGroup
      }
  }

  private static func storedRGB32PreviewLayout(_ document: CraftDocument) -> StoredRGB32PreviewLayout? {
    if RasterStackPreview.hasHierarchy(document) { return .hierarchy }
    let visible = document.layers.filter { $0.visible && $0.opacity > 0 }
    guard (2...64).contains(visible.count),
      supportsStoredRGB32NormalLayers(document, allowsAlignedMaskFilters: true) else { return nil }
    // Use the direct two-raster check for masks with no filtered coverage.
    // The deferred, bounded verifier can compare aligned filters after decoding.
    if visible.count == 2, visible.contains(where: { $0.mask != nil }),
      visible.allSatisfy(RGB32NormalRenderer.supportsStoredPixelMask) { return nil }
    return .flatStack
  }

  /// A real merged preview can identify the rounding in a Normal RGB32 stack
  /// when every contributing raster and mask sample is already represented.
  @inline(never)
  private static func verifyStoredRGB32Preview(_ witness: DeferredStoredRGB32Preview,
    document: inout CraftDocument
  ) throws {
    let layers = document.layers
    let bandHeight = Surface.tileSide
    let bandBytes = storageBytes(width: document.width, height: min(bandHeight, document.height))
    let first = layers.first { $0.visible && $0.opacity > 0 }
    let testsWhitePadding = witness.layout == .flatStack && first.map { layer in
      guard case .raster(let pixels) = layer.content else { return false }
      return layer.x > 0 || layer.y > 0 || layer.x + pixels.width < document.width
        || layer.y + pixels.height < document.height
    } == true
    // Budget the additional composition passes independently of ordinary
    // import. A shifted first layer needs two candidate backdrop values.
    let maximumLayerPixels = (testsWhitePadding ? 8 : 16) * 1024 * 1024
    guard (2...64).contains(layers.count), document.width <= maximumLayerPixels / layers.count / document.height,
      bandBytes <= witness.remainingHeapBytes / (testsWhitePadding ? 8 : 4),
      supportsStoredRGB32NormalLayers(document, allowsAlignedMaskFilters: witness.layout == .flatStack)
    else { return }

    let canvas = IntRect(x: 0, y: 0, width: document.width, height: document.height)
    let merged = try PSDChannelReader(witness.source, width: canvas.width, height: canvas.height,
      depth: 32, channels: witness.channels, format: witness.format)
    let facts = CompositionFacts(document)
    var encodings = candidateRGB32Encodings(hasAlpha: witness.hasAlpha, testsWhitePadding: testsWhitePadding)
    var bands: [RGB32PreviewEncoding.Composition: Surface] = [:]
    var candidate = document
    let verified = try inspectMergedRGB32Preview(merged, hasAlpha: witness.hasAlpha, height: canvas.height, region: canvas) {
      x, y, expected in
      if x == 0, y % bandHeight == 0 {
        let band = IntRect(x: 0, y: y, width: canvas.width, height: min(bandHeight, canvas.height - y))
        bands.removeAll(keepingCapacity: true)
        for encoding in encodings where bands[encoding.composition] == nil {
          candidate.sourceMetadata?[RGB32NormalRenderer.Arithmetic.metadataKey] = Data([encoding.arithmetic.rawValue])
          candidate.sourceMetadata?[RGB32NormalRenderer.whitePaddingKey] =
            encoding.composition.whitePadding ? Data([1]) : nil
          do {
            let rendered = switch witness.layout {
            case .hierarchy:
              try RGB32HierarchyRenderer.composite(candidate, region: band, facts: facts)
            case .flatStack:
              try RGB32NormalRenderer.composite(candidate, over: Renderer.emptyCanvas(candidate), region: band, facts: facts)
            }
            guard let rendered else { return false }
            bands[encoding.composition] = rendered
          } catch is CancellationError {
            throw CancellationError()
          } catch {
            // Optional preview evidence must not prevent opening editable layers.
            return false
          }
        }
      }
      encodings.removeAll { encoding in
        guard let rendered = bands[encoding.composition] else { return true }
        let measured = PSDMergedSample.encodeLinear(rendered.linearPixel(x: x, y: y), transparency: encoding.whiteMatte)
        return !measured.hasSameBits(as: expected)
      }
      return !encodings.isEmpty
    }
    if verified { recordRGB32PreviewEncoding(encodings, hasAlpha: witness.hasAlpha, document: &document) }
  }

  private static func retainMergedRGB32VectorCoverage(_ merged: PSDChannelReader, hasAlpha: Bool,
    document: inout CraftDocument, remainingHeapBytes: Int
  ) throws {
    if let pair = MergedRGB32RasterPair(in: document) {
      try retainMergedRGB32RasterPair(pair, merged: merged, hasAlpha: hasAlpha, document: &document,
        remainingHeapBytes: remainingHeapBytes)
      return
    }
    if try retainStoredRGB32PairEncoding(merged, hasAlpha: hasAlpha,
      rasters: mergedRGB32Rasters(in: document), document: &document) { return }
    guard hasAlpha else { return }
    var bytes = remainingHeapBytes
    var recoveries: [MergedRGB32VectorRecovery] = []
    for (source, vector, validation) in mergedRGB32VectorSources(in: document) where vector.importedCoverage == nil {
      if let recovery = try MergedRGB32VectorRecovery(source: source, vector: vector, validation: validation,
        remainingHeapBytes: &bytes) {
        recoveries.append(recovery)
      }
    }
    guard let top = recoveries.map(\.validation.y).min(),
      let bottom = recoveries.map({ $0.validation.y + $0.validation.height }).max() else { return }
    try merged.discardRows(3 * document.height + top)
    for y in top..<bottom {
      try Task.checkCancellation()
      let row = try merged.nextRow()
      for index in recoveries.indices {
        try recoveries[index].read(row, y: y)
      }
    }
    for recovery in recoveries {
      if let vector = recovery.recovered(canvasWidth: document.width, canvasHeight: document.height) {
        document.layers[recovery.source.index].vectorMask = vector
      }
    }
  }

  private struct MergedAlphaOverlap {
    let region: IntRect
    let layerX: Int
    let layerY: Int
    let pixels: Surface?
    let opacity: Int
    let mask: LayerMaskSampler?

    func alpha(x: Int, y: Int, in pixels: Surface) -> Int {
      let sample = Int((coveredPixel(x: x, y: y, in: pixels).a * 255).rounded())
      return (sample * opacity + 127) / 255
    }

    func sample(x: Int, y: Int) -> (pixel: Pixel, opacity: Float)? {
      guard region.contains(x, y), let pixels else { return nil }
      return (coveredPixel(x: x, y: y, in: pixels), Float(opacity) / 255)
    }

    private func coveredPixel(x: Int, y: Int, in pixels: Surface) -> Pixel {
      var source = pixels.pixel(x: x - layerX, y: y - layerY)
      if let mask {
        let coverage = mask.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5)
        source.a *= PixelDepth.u8.quantize(coverage)
      }
      return source
    }
  }

  /// A vector-only layer can contribute known alpha when its PSD stores the
  /// unmodulated mask samples. An active path without those samples is ambiguous.
  private static func hasKnownRecoveryMask(_ layer: Layer, in document: CraftDocument,
    integerNormalRaster: Bool
  ) -> Bool {
    let properties = layer.effectiveMaskProperties
    let pixel = properties.enabled ? layer.mask : nil
    if let vector = layer.vectorMask, vector.enabled {
      return integerNormalRaster && pixel == nil && vector.savedCoverage(in: document).map { $0.extent == nil } == true
    }
    guard let pixel else { return true }
    return integerNormalRaster && pixel.depth == .u8 && layer.maskCoordinateTransform.mapsPixelGrid
      && (properties.feather == 0 || properties.feather == 2.5)
  }

  /// Undo one rounded RGB8 source-over alpha step. An empty range marks a
  /// sample whose stored composite cannot establish the original coverage.
  private static func maskAlphaLimits(lower: UInt8, upper: UInt8, sibling: Int) -> (UInt8, UInt8) {
    unscaleMaskAlpha(lower: Int(lower) - sibling, upper: Int(upper) - sibling, by: 255 - sibling)
  }

  /// Exact inverse bounds for rounding a byte times a byte fraction.
  private static func unscaleMaskAlpha(lower: Int, upper: Int, by multiplier: Int) -> (UInt8, UInt8) {
    guard lower <= upper, upper >= 0, lower <= multiplier else { return (255, 0) }
    guard multiplier > 0 else { return (0, 255) }
    let first = max(0, lower * 255 - 127)
    let last = upper * 255 + 127
    return (UInt8(clamping: (first + multiplier - 1) / multiplier),
      UInt8(clamping: last / multiplier))
  }

  /// A folder can store the product of its path coverage and editable user mask.
  /// Where the product permits several path values, prefer the rendered curve.
  private static func uncombinedFolderVectorMask(_ combined: Surface, bounds: PSDMaskRecord.Bounds,
    vector: VectorMask, user: Surface, userBounds: PSDMaskRecord.Bounds, outside: UInt8,
    combinedOutside: UInt8, document: CraftDocument
  ) throws -> ImportedVectorMaskCoverage? {
    let region = try VectorPathGeometry.filledRegion(vector.path)
    let rectangle = try VectorRasterizer.folderRectangleCoverage(vector.path, in: document)
    let expectedOutside: UInt8 = region.inverted && outside == 255 ? 255 : 0
    guard combinedOutside == expectedOutside, !region.inverted || rectangle != nil else { return nil }
    let preferred = try rectangle == nil
      ? VectorRasterizer.coverageBytes(region, width: bounds.width, height: bounds.height,
        origin: PathPoint(Double(bounds.x), Double(bounds.y))) : []
    func estimate(x: Int, y: Int) -> UInt8 {
      guard let rectangle else { return preferred[y * bounds.width + x] }
      let relativeX = bounds.x + x - rectangle.x, relativeY = bounds.y + y - rectangle.y
      guard relativeX >= 0, relativeX < rectangle.samples.width,
        relativeY >= 0, relativeY < rectangle.samples.height else { return UInt8(rectangle.outside * 255) }
      return UInt8((rectangle.samples.pixel(x: relativeX, y: relativeY).r * 255).rounded())
    }
    var samples = combined
    var exactRectangle = rectangle != nil
    for row in 0..<bounds.height {
      try Task.checkCancellation()
      let y = bounds.y + row - userBounds.y
      for column in 0..<bounds.width {
        let x = bounds.x + column - userBounds.x
        let userByte = x >= 0 && y >= 0 && x < userBounds.width && y < userBounds.height
          ? Int((user.pixel(x: x, y: y).r * 255).rounded()) : Int(outside)
        let combinedByte = Int((combined.pixel(x: column, y: row).r * 255).rounded())
        let (lower, upper) = unscaleMaskAlpha(lower: combinedByte, upper: combinedByte, by: userByte)
        guard lower <= upper else { return nil }
        let preferred = estimate(x: column, y: row)
        let recovered = max(lower, min(upper, preferred))
        if recovered != preferred { exactRectangle = false }
        if recovered != combinedByte {
          let value = Float(recovered) / 255
          samples.setPixel(x: column, y: row, Pixel(value, value, value))
        }
      }
    }
    // The stored product may clip or extend the vector's own rectangle.
    // Keep the independent samples when the measured coverage matches.
    if exactRectangle, let rectangle { return rectangle }
    guard !region.inverted else { return nil }
    return ImportedVectorMaskCoverage(samples: samples, x: bounds.x, y: bounds.y, outside: 0,
      canvasWidth: document.width, canvasHeight: document.height)
  }

  private static func layerAlphaLimits(_ merged: [UInt8], canvasY: Int, crop: IntRect,
    below: [MergedAlphaOverlap], above: [MergedAlphaOverlap]
  ) -> (lower: [UInt8], upper: [UInt8]) {
    var lower = merged, upper = merged
    for overlap in above.reversed()
    where canvasY >= overlap.region.y && canvasY < overlap.region.y + overlap.region.height {
      for x in overlap.region.x..<(overlap.region.x + overlap.region.width) {
        let column = x - crop.x
        guard let pixels = overlap.pixels else {
          (lower[column], upper[column]) = (255, 0)
          continue
        }
        let alpha = overlap.alpha(x: x, y: canvasY, in: pixels)
        guard alpha > 0 else { continue }
        (lower[column], upper[column]) = maskAlphaLimits(
          lower: lower[column], upper: upper[column], sibling: alpha)
      }
    }
    if !below.isEmpty {
      var backdrop = [Int16](repeating: 0, count: crop.width)
      for overlap in below
      where canvasY >= overlap.region.y && canvasY < overlap.region.y + overlap.region.height {
        for x in overlap.region.x..<(overlap.region.x + overlap.region.width) {
          let column = x - crop.x
          guard let pixels = overlap.pixels else {
            backdrop[column] = -1
            continue
          }
          let existing = Int(backdrop[column])
          guard existing >= 0 else { continue }
          let alpha = overlap.alpha(x: x, y: canvasY, in: pixels)
          backdrop[column] = Int16(existing + alpha - (existing * alpha + 127) / 255)
        }
      }
      for column in backdrop.indices where backdrop[column] != 0 {
        (lower[column], upper[column]) = backdrop[column] < 0 ? (255, 0) : maskAlphaLimits(
          lower: lower[column], upper: upper[column], sibling: Int(backdrop[column]))
      }
    }
    for column in lower.indices where lower[column] > upper[column] {
      (lower[column], upper[column]) = (0, 255)
    }
    return (lower, upper)
  }

  /// Invert a rounded byte blend over an opaque backdrop. The slope is
  /// negative when increasing the unknown moves the result toward darkness.
  private static func invertByteBlend(_ output: ClosedRange<Int>, offset: Int,
    slope: Int
  ) -> ClosedRange<Int>? {
    let minimum = output.lowerBound * 255 - 127
    let maximum = output.upperBound * 255 + 127
    guard slope != 0 else { return (minimum...maximum).contains(offset) ? 0...255 : nil }
    let increasing = slope > 0
    let start = increasing ? offset : offset + slope * 255
    let step = abs(slope)
    let low = (max(0, minimum - start) + step - 1) / step
    let high = min(255, (maximum - start) / step)
    guard maximum >= start, low <= high else { return nil }
    return increasing ? low...high : (255 - high)...(255 - low)
  }

  private static func opaqueMaskAlphaLimits(under backdrop: Pixel, raster: Pixel, opacity: Int,
    expected: SIMD3<UInt8>, foreground: [(pixel: Pixel, opacity: Float)]
  ) -> ClosedRange<UInt8>? {
    let foreground = foreground.map {
      RGB8RasterSample($0.pixel, opacity: RGB8RasterSample.byte($0.opacity))
    }
    let stored = SIMD3<Int>(Int(expected.x), Int(expected.y), Int(expected.z))
    guard let input = opaqueColorLimits(before: foreground, expected: stored) else { return nil }
    return RGB8RasterSample(raster, opacity: opacity)
      .invertedCoverage(given: input, over: RGB8RasterSample.rgb(backdrop))
  }

  /// Use color alone when known layers below the editable mask are fully
  /// opaque. Else refine an observed alpha interval against white-matted RGB.
  private static func maskAlphaLimitsMatchingRGB(_ range: ClosedRange<UInt8>, raster: Pixel,
    opacity: Float, expected: SIMD3<UInt8>, x: Int, y: Int, observedAlpha: UInt8?,
    below: [MergedAlphaOverlap], above: [MergedAlphaOverlap]
  ) -> ClosedRange<UInt8>? {
    let backdrop = below.reduce(Pixel.clear) { result, overlap in
      guard let sample = overlap.sample(x: x, y: y) else { return result }
      return NormalLayerComposite.composite(backdrop: result, source: sample.pixel,
        opacity: sample.opacity, depth: .u8)
    }
    if backdrop.a == 1, observedAlpha == nil || observedAlpha == 255 {
      let opacityByte = NormalLayerComposite.clippingOpacity(opacity, depth: .u8)
      let foreground = above.compactMap { $0.sample(x: x, y: y) }
      guard let colors = opaqueMaskAlphaLimits(under: backdrop, raster: raster, opacity: opacityByte,
        expected: expected, foreground: foreground)
      else { return nil }
      let low = max(range.lowerBound, colors.lowerBound)
      let high = min(range.upperBound, colors.upperBound)
      return low <= high ? low...high : nil
    }
    guard observedAlpha != nil, range.lowerBound != 0 || range.upperBound != 255 else { return nil }
    let foreground = above.compactMap { $0.sample(x: x, y: y) }
    func storedByte(_ value: Float) -> UInt8 { UInt8((value * 255).rounded()) }
    var first: UInt8?, last: UInt8?, count = 0
    for value in range {
      var source = raster
      source.a *= Float(value) / 255
      let base = NormalLayerComposite.composite(backdrop: backdrop, source: source,
        opacity: opacity, depth: .u8)
      let composited = foreground.reduce(base) { result, sample in
        NormalLayerComposite.composite(backdrop: result, source: sample.pixel,
          opacity: sample.opacity, depth: .u8)
      }
      let matte = PSDMergedSample.encode(composited, depth: 8)
      guard SIMD3(storedByte(matte.r), storedByte(matte.g), storedByte(matte.b)) == expected
      else { continue }
      first = first ?? value
      last = value
      count += 1
    }
    guard let first, let last, Int(last) - Int(first) + 1 == count else { return nil }
    return first...last
  }

  private struct MergedSelectionTarget {
    let layer: Layer
    let raster: Surface
    var vector: VectorMask
    var captured: ImportedVectorMaskCoverage
    let crop: IntRect
    let opaqueRaster: ImportedVectorMaskCoverage.MergedSelection.OpaqueRaster?
    let userValue: Pixel

    init?(layer: Layer, document: CraftDocument) {
      guard layer.parentID == nil, layer.blendMode == .normal, !layer.isClipped,
        layer.style == nil, layer.affine == nil, layer.warp == nil, layer.smartFilters == nil,
        layer.smartObject == nil, case .raster(let raster) = layer.content,
        let userMask = layer.mask, let mask = layer.vectorMask, let captured = mask.savedCoverage(in: document),
        let extent = captured.extent
      else { return nil }
      let rasterBounds = IntRect(x: layer.x, y: layer.y, width: raster.width, height: raster.height)
        .clipped(toWidth: document.width, height: document.height)
      let crop: IntRect
      let opaqueRaster: ImportedVectorMaskCoverage.MergedSelection.OpaqueRaster?
      let userValue: Pixel
      switch extent {
      case .cropped:
        crop = IntRect(x: captured.x, y: captured.y, width: captured.samples.width, height: captured.samples.height)
        guard rasterBounds.contains(crop.x, crop.y),
          rasterBounds.contains(crop.x + crop.width - 1, crop.y + crop.height - 1)
        else { return nil }
        opaqueRaster = nil
        userValue = .white
      case .excluding:
        let transform = layer.maskCoordinateTransform
        crop = rasterBounds
        guard crop.width > 0, crop.height > 0, transform.mapsPixelGrid,
          transform.a == 1, transform.b == 0, transform.c == 0, transform.d == 1
        else { return nil }
        let userBounds = IntRect(x: Int(transform.tx) - captured.x, y: Int(transform.ty) - captured.y,
          width: userMask.width, height: userMask.height)
        opaqueRaster = .init(bounds: IntRect(x: crop.x - captured.x, y: crop.y - captured.y,
          width: crop.width, height: crop.height), userMaskBounds: userBounds)
        userValue = .black
      }
      self.layer = layer
      self.raster = raster
      self.vector = mask
      self.captured = captured
      self.crop = crop
      self.opaqueRaster = opaqueRaster
      self.userValue = userValue
    }

    mutating func apply(_ samples: Surface, containsIntervals: Bool, to target: inout Layer) throws {
      captured.mergedSelection = .init(samples: samples, mask: vector, opaqueRaster: opaqueRaster,
        containsIntervals: containsIntervals ? true : nil)
      vector.importedCoverage = captured
      target.vectorMask = vector
      if let userMask = layer.mask {
        // The importer proved a uniform user mask when extracting vector samples.
        target.mask = try Surface(width: userMask.width, height: userMask.height, fill: userValue)
      }
    }
  }

  /// An RGB8 source contribution. Opacity and original
  /// pixel alpha are separate byte multiplications in Photoshop.
  private struct RGB8RasterSample {
    let pixel: Pixel
    let channels: SIMD3<Int>
    let alpha: Int
    let opacity: Int

    init(_ pixel: Pixel, opacity: Int) {
      self.pixel = pixel
      channels = Self.rgb(pixel)
      alpha = Self.byte(pixel.a)
      self.opacity = opacity
    }

    static func byte(_ value: Float) -> Int { Int((value * 255).rounded()) }
    static func rgb(_ pixel: Pixel) -> SIMD3<Int> { .init(byte(pixel.r), byte(pixel.g), byte(pixel.b)) }

    static func scale(_ value: Int, by weight: Int) -> Int { (value * weight + 127) / 255 }

    var coveredAlpha: Int { Self.scale(alpha, by: opacity) }

    func maskedAlpha(_ coverage: Int) -> Int { Self.scale(Self.scale(alpha, by: coverage), by: opacity) }

    func over(_ backdrop: Pixel, alpha: Int? = nil) -> Pixel {
      var source = pixel
      source.a = Float(alpha ?? coveredAlpha) / 255
      return NormalLayerComposite.composite(backdrop: backdrop, source: source, depth: .u8)
    }

    func over(_ backdrop: SIMD3<Int>, alpha: Int? = nil) -> SIMD3<Int> {
      let weight = alpha ?? coveredAlpha
      var color = backdrop
      for channel in 0..<3 {
        color[channel] = (channels[channel] * weight + backdrop[channel] * (255 - weight) + 127) / 255
      }
      return color
    }

    func invertedCoverage(given output: [ClosedRange<Int>], over backdrop: SIMD3<Int>) -> ClosedRange<UInt8>? {
      var low = 0, high = 255
      for channel in 0..<3 {
        let below = backdrop[channel]
        guard let possible = invertByteBlend(output[channel], offset: below * 255,
          slope: channels[channel] - below)
        else { return nil }
        low = max(low, possible.lowerBound)
        high = min(high, possible.upperBound)
      }
      return coverageLimits(lowerAlpha: low, upperAlpha: high)
    }

    func coverageLimits(lowerAlpha: Int, upperAlpha: Int) -> ClosedRange<UInt8>? {
      let unscaled = unscaleMaskAlpha(lower: lowerAlpha, upper: upperAlpha, by: opacity)
      let result = unscaleMaskAlpha(lower: Int(unscaled.0), upper: Int(unscaled.1), by: alpha)
      return result.0 <= result.1 ? result.0...result.1 : nil
    }
  }

  private static func opaqueColorLimits(before layers: [RGB8RasterSample], expected: SIMD3<Int>)
    -> [ClosedRange<Int>]?
  {
    var unblended: [ClosedRange<Int>] = []
    for channel in 0..<3 {
      let value = expected[channel]
      var interval = value...value
      for layer in layers.reversed() {
        let alpha = layer.coveredAlpha
        guard let result = invertByteBlend(interval, offset: layer.channels[channel] * alpha, slope: 255 - alpha)
        else { return nil }
        interval = result
      }
      unblended.append(interval)
    }
    return unblended
  }

  /// Visit the effective alpha values nearest to the original lower mask.
  /// Multiple adjacent mask values can round to the same effective alpha.
  private static func nearestPairedMaskBytes(_ preferred: SIMD2<UInt8>, lower: RGB8RasterSample,
    matchingUpper: (_ lowerAlpha: Int, _ maximumDistance: Int) -> UInt8?
  ) -> SIMD2<UInt8>? {
    let first = Int(preferred.x), second = Int(preferred.y)
    var nearest: SIMD2<UInt8>?, distance = Int.max
    var visited = Set<Int>()
    func consider(_ candidate: Int, radius: Int) {
      guard (0...255).contains(candidate), radius < distance else { return }
      let alpha = lower.maskedAlpha(candidate)
      guard visited.insert(alpha).inserted,
        let value = matchingUpper(alpha, min(255, distance - radius - 1))
      else { return }
      let cost = radius + abs(Int(value) - second)
      if cost < distance {
        nearest = SIMD2(UInt8(candidate), value)
        distance = cost
      }
    }
    consider(first, radius: 0)
    // A transparent lower pixel cannot change at any other coverage.
    guard lower.coveredAlpha > 0 else { return nearest }
    for radius in 1...max(first, 255 - first) {
      guard radius < distance else { break }
      consider(first - radius, radius: radius)
      consider(first + radius, radius: radius)
    }
    return nearest
  }

  /// In an opaque stack each color is a rounded byte blend. Solve the upper
  /// mask from the color interval for each possible lower alpha.
  private static func pairedOpaqueMaskCorrection(lower: RGB8RasterSample, upper: RGB8RasterSample,
    backdrop: SIMD3<Int>, between: [RGB8RasterSample], after: [RGB8RasterSample],
    preferred: SIMD2<UInt8>, expected: SIMD3<Int>
  ) -> SIMD2<UInt8>? {
    func intermediate(_ alpha: Int) -> SIMD3<Int> {
      between.reduce(lower.over(backdrop, alpha: alpha)) { $1.over($0) }
    }
    let base = intermediate(lower.maskedAlpha(Int(preferred.x)))
    let direct = upper.over(base, alpha: upper.maskedAlpha(Int(preferred.y)))
    guard after.reduce(direct, { $1.over($0) }) != expected,
      let inputs = opaqueColorLimits(before: after, expected: expected)
    else { return nil }
    return nearestPairedMaskBytes(preferred, lower: lower) { alpha, _ in
      guard let possible = upper.invertedCoverage(given: inputs, over: intermediate(alpha)) else { return nil }
      return min(possible.upperBound, max(preferred.y, possible.lowerBound))
    }
  }

  /// Reverse saved alpha through the known foreground, then search only the
  /// upper alpha bytes still possible at each lower mask value.
  private static func pairedTranslucentMaskCorrection(lower: RGB8RasterSample, upper: RGB8RasterSample,
    backdrop: Pixel, between: [RGB8RasterSample], after: [RGB8RasterSample],
    preferred: SIMD2<UInt8>, expected: SIMD3<Int>, observedAlpha: UInt8
  ) -> SIMD2<UInt8>? {
    func intermediate(_ alpha: Int) -> Pixel {
      between.reduce(lower.over(backdrop, alpha: alpha)) { $1.over($0) }
    }
    func agrees(_ backdrop: Pixel, upperAlpha: Int) -> Bool {
      let combined = after.reduce(upper.over(backdrop, alpha: upperAlpha)) { $1.over($0) }
      guard RGB8RasterSample.byte(combined.a) == Int(observedAlpha) else { return false }
      return RGB8RasterSample.rgb(PSDMergedSample.encode(combined, depth: 8)) == expected
    }
    let base = intermediate(lower.maskedAlpha(Int(preferred.x)))
    guard !agrees(base, upperAlpha: upper.maskedAlpha(Int(preferred.y))) else { return nil }
    var mergedLow = observedAlpha, mergedHigh = observedAlpha
    for raster in after.reversed() {
      let alpha = raster.coveredAlpha
      guard alpha != 255 else { return nil }
      (mergedLow, mergedHigh) = maskAlphaLimits(lower: mergedLow, upper: mergedHigh, sibling: alpha)
      guard mergedLow <= mergedHigh else { return nil }
    }
    let preferredUpper = Int(preferred.y)
    return nearestPairedMaskBytes(preferred, lower: lower) { lowerAlpha, maximumDistance in
      let backdrop = intermediate(lowerAlpha)
      let alpha = RGB8RasterSample.byte(backdrop.a)
      let possible = maskAlphaLimits(lower: mergedLow, upper: mergedHigh, sibling: alpha)
      let minimum = max(Int(possible.0), upper.maskedAlpha(max(0, preferredUpper - maximumDistance)))
      let maximum = min(Int(possible.1), upper.maskedAlpha(min(255, preferredUpper + maximumDistance)))
      guard minimum <= maximum else { return nil }
      var nearest: UInt8?, distance = maximumDistance + 1
      for candidate in minimum...maximum {
        guard let coverage = upper.coverageLimits(lowerAlpha: candidate, upperAlpha: candidate) else { continue }
        let value = min(coverage.upperBound, max(preferred.y, coverage.lowerBound))
        let cost = abs(Int(value) - preferredUpper)
        guard cost < distance, agrees(backdrop, upperAlpha: candidate) else { continue }
        nearest = value
        distance = cost
        if cost == 0 { break }
      }
      return nearest
    }
  }

  private struct MaskCorrectionRow {
    var lower: [UInt8]
    var upper: [UInt8]

    init(width: Int) {
      lower = [UInt8](repeating: 0, count: width)
      upper = [UInt8](repeating: 255, count: width)
    }

    mutating func set(_ value: UInt8, column: Int) {
      lower[column] = value
      upper[column] = value
    }
  }

  /// Flush only changed bands into the existing paged interval storage.
  private final class MaskCorrectionWriter {
    let crop: IntRect
    let output: Surface.PagedBuilder
    private var stripe: PSDPlaneScratch?
    private var empty: MaskCorrectionRow?
    private var changedBand = false
    private(set) var hasSamples = false

    init(crop: IntRect, backing: RasterTileStore?) throws {
      self.crop = crop
      output = try Surface.PagedBuilder(width: crop.width, height: crop.height, fill: Pixel(0, 1, 0),
        backing: backing)
    }

    func accept(_ corrections: MaskCorrectionRow?, canvasY: Int) throws {
      let y = canvasY - crop.y
      guard (0..<crop.height).contains(y) else { return }
      let local = y % Surface.tileSide
      if corrections != nil, stripe == nil {
        stripe = try PSDPlaneScratch(width: crop.width, height: min(Surface.tileSide, crop.height),
          depth: 8, components: 3)
        empty = MaskCorrectionRow(width: crop.width)
      }
      guard let stripe, let empty else { return }
      if let corrections {
        if !changedBand { for row in 0..<local { try write(empty, to: stripe, row: row) } }
        try write(corrections, to: stripe, row: local)
        changedBand = true
        hasSamples = true
      } else if changedBand {
        try write(empty, to: stripe, row: local)
      }
      if changedBand, local + 1 == Surface.tileSide || y + 1 == crop.height {
        try PSDRasterPaging.appendMaskIntervalBand(stripe, to: output,
          width: crop.width, y: y - local, height: local + 1)
        changedBand = false
      }
    }

    private func write(_ values: MaskCorrectionRow, to stripe: PSDPlaneScratch, row: Int) throws {
      try stripe.write(values.lower, row: row, component: 0)
      try stripe.write(values.upper, row: row, component: 1)
      try stripe.write(values.lower, row: row, component: 2)
    }
  }

  private static func retainPairedSelectionMasks(_ merged: PSDChannelReader, hasAlpha: Bool,
    indices: [Int], visible: [Int], document: inout CraftDocument, paging: PSDRasterPaging.Context?,
    remainingHeapBytes: Int
  ) throws {
    let firstIndex = indices[0], secondIndex = indices[1]
    guard var first = MergedSelectionTarget(layer: document.layers[firstIndex], document: document),
      var second = MergedSelectionTarget(layer: document.layers[secondIndex], document: document),
      let window = try LayerLayout.union([first.crop, second.crop])
    else { return }
    var below: [MergedAlphaOverlap] = [], between: [MergedAlphaOverlap] = [], above: [MergedAlphaOverlap] = []
    for index in visible where index != firstIndex && index != secondIndex {
      let layer = document.layers[index]
      guard case .raster(let raster) = layer.content, layer.video == nil else { return }
      let bounds = IntRect(x: layer.x, y: layer.y, width: raster.width, height: raster.height)
        .clipped(toWidth: document.width, height: document.height)
      guard bounds.x < window.x + window.width, bounds.x + bounds.width > window.x,
        bounds.y < window.y + window.height, bounds.y + bounds.height > window.y
      else { continue }
      guard hasKnownRecoveryMask(layer, in: document, integerNormalRaster: true) else { return }
      let mask = try LayerMaskSampler.make(layer: layer, document: document, pixelRegion: nil, vectorViewport: window)
      let overlap = MergedAlphaOverlap(region: bounds, layerX: layer.x, layerY: layer.y, pixels: raster,
        opacity: NormalLayerComposite.clippingOpacity(layer.opacity, depth: .u8), mask: mask)
      if index < firstIndex { below.append(overlap) }
      else if index < secondIndex { between.append(overlap) }
      else { above.append(overlap) }
    }
    guard hasAlpha || !below.isEmpty else { return }
    let firstBytes = storageBytes(width: first.crop.width, height: first.crop.height)
    let secondBytes = storageBytes(width: second.crop.width, height: second.crop.height)
    if let paging {
      guard paging.backing.hasCapacity(for: firstBytes + secondBytes),
        (try? paging.admitRaster(bytes: firstBytes)) != nil,
        (try? paging.admitRaster(bytes: secondBytes)) != nil
      else { return }
    } else {
      guard firstBytes + secondBytes <= remainingHeapBytes else { return }
    }

    let firstWriter = try MaskCorrectionWriter(crop: first.crop, backing: paging?.backing)
    let secondWriter = try MaskCorrectionWriter(crop: second.crop, backing: paging?.backing)
    let firstMask = try LayerMaskSampler.make(layer: first.layer, document: document, pixelRegion: nil,
      vectorViewport: first.crop)
    let secondMask = try LayerMaskSampler.make(layer: second.layer, document: document, pixelRegion: nil,
      vectorViewport: second.crop)
    let firstOpacity = NormalLayerComposite.clippingOpacity(first.layer.opacity, depth: .u8)
    let secondOpacity = NormalLayerComposite.clippingOpacity(second.layer.opacity, depth: .u8)
    let colorPlanes = try merged.detachMergedRGBPlanes(height: document.height, rows: window.y..<(window.y + window.height))
    if hasAlpha { try merged.discardRows(window.y) }

    for y in window.y..<(window.y + window.height) {
      try Task.checkCancellation()
      let rgb = try colorPlanes.map { try $0.nextRow() }
      let savedAlpha = try hasAlpha ? merged.nextRow() : nil
      var firstRow: MaskCorrectionRow?, secondRow: MaskCorrectionRow?
      for x in window.x..<(window.x + window.width) {
        let inFirst = first.crop.contains(x, y), inSecond = second.crop.contains(x, y)
        guard inFirst || inSecond else { continue }
        let firstPixel = inFirst ? first.raster.pixel(x: x - first.layer.x, y: y - first.layer.y) : .clear
        let secondPixel = inSecond ? second.raster.pixel(x: x - second.layer.x, y: y - second.layer.y) : .clear
        guard firstPixel.a > 0 || secondPixel.a > 0 else { continue }
        let backdrop = below.reduce(Pixel.clear) { result, overlap in
          guard let sample = overlap.sample(x: x, y: y) else { return result }
          return NormalLayerComposite.composite(backdrop: result, source: sample.pixel, opacity: sample.opacity, depth: .u8)
        }
        if backdrop.a != 1, savedAlpha == nil { continue }
        if backdrop.a == 1, let savedAlpha, savedAlpha[x] != 255 { continue }
        func known(_ overlaps: [MergedAlphaOverlap]) -> [RGB8RasterSample] {
          overlaps.compactMap { overlap in
            overlap.sample(x: x, y: y).map { RGB8RasterSample($0.pixel, opacity: overlap.opacity) }
          }
        }
        func preferred(_ sampler: LayerMaskSampler?, active: Bool) -> UInt8 {
          guard active else { return 0 }
          let value = sampler?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
          return UInt8(RGB8RasterSample.byte(value))
        }
        let baseline = SIMD2(preferred(firstMask, active: inFirst), preferred(secondMask, active: inSecond))
        let expected = SIMD3(Int(rgb[0][x]), Int(rgb[1][x]), Int(rgb[2][x]))
        let lower = RGB8RasterSample(firstPixel, opacity: firstOpacity)
        let upper = RGB8RasterSample(secondPixel, opacity: secondOpacity)
        let middle = known(between), later = known(above)
        let correction: SIMD2<UInt8>?
        if backdrop.a == 1 {
          correction = pairedOpaqueMaskCorrection(lower: lower, upper: upper,
            backdrop: RGB8RasterSample.rgb(backdrop), between: middle, after: later,
            preferred: baseline, expected: expected)
        } else if let savedAlpha {
          correction = pairedTranslucentMaskCorrection(lower: lower, upper: upper,
            backdrop: backdrop, between: middle, after: later, preferred: baseline,
            expected: expected, observedAlpha: savedAlpha[x])
        } else {
          correction = nil
        }
        guard let found = correction else { continue }
        if inFirst, found.x != baseline.x {
          if firstRow == nil { firstRow = MaskCorrectionRow(width: first.crop.width) }
          firstRow?.set(found.x, column: x - first.crop.x)
        }
        if inSecond, found.y != baseline.y {
          if secondRow == nil { secondRow = MaskCorrectionRow(width: second.crop.width) }
          secondRow?.set(found.y, column: x - second.crop.x)
        }
      }
      try firstWriter.accept(firstRow, canvasY: y)
      try secondWriter.accept(secondRow, canvasY: y)
    }
    for plane in colorPlanes { try plane.discardRemaining() }
    // An excluding mask also needs its document-sized rasterization extent
    // when the path-derived bytes already match in this layer.
    if firstWriter.hasSamples || first.opaqueRaster != nil {
      try first.apply(firstWriter.output.finish(), containsIntervals: true, to: &document.layers[firstIndex])
    }
    if secondWriter.hasSamples || second.opaqueRaster != nil {
      try second.apply(secondWriter.output.finish(), containsIntervals: true, to: &document.layers[secondIndex])
    }
    if !hasAlpha { document.sourceMetadata?[PSDAuxiliaryChannels.opaqueRGB8PreviewKey] = Data([1]) }
  }

  private enum MaskStackInfluence {
    case raster(RGB8RasterSample)
    case beginGroup
    case endGroup(Int)
  }

  private struct MaskStackPixel {
    var pixel: Pixel = .clear
    var backdrops: [Pixel] = []

    mutating func apply(_ influence: MaskStackInfluence) {
      switch influence {
      case .raster(let sample): pixel = sample.over(pixel)
      case .beginGroup: backdrops.append(pixel)
      case .endGroup(let opacity):
        pixel = Renderer.RGB8PassThroughStack.Attenuation.apply(before: backdrops.removeLast(), after: pixel, opacity: opacity)
      }
    }
  }

  private struct MaskStackStep {
    let target: Int
    let raster: RGB8RasterSample
    let preferred: UInt8
    var foreground: [MaskStackInfluence] = []

    func over(_ backdrop: MaskStackPixel, alpha: Int) -> MaskStackPixel {
      var state = backdrop
      state.pixel = raster.over(state.pixel, alpha: alpha)
      for influence in foreground { state.apply(influence) }
      return state
    }
  }

  private struct MaskStackChoice {
    let coverage: UInt8
    let alpha: Int
    let distance: Int
  }

  /// When several depths can change the same pixel, search progressively
  /// farther from the path samples in total byte distance. Collapse bytes
  /// with identical effective alpha and prune branches that cannot reach the
  /// saved alpha. A bounded search protects loading against stale previews.
  private static func closestStackedMaskBytes(_ steps: [MaskStackStep], backdrop: MaskStackPixel,
    expected: SIMD3<Int>, observedAlpha: UInt8, remainingWork: inout Int, grouped: Bool
  ) -> [UInt8]? {
    func matches(_ pixel: Pixel) -> Bool {
      RGB8RasterSample.byte(pixel.a) == Int(observedAlpha)
        && RGB8RasterSample.rgb(PSDMergedSample.encode(pixel, depth: 8)) == expected
    }
    let defaultPixel = steps.reduce(backdrop) { pixel, step in
      step.over(pixel, alpha: step.raster.maskedAlpha(Int(step.preferred)))
    }
    guard !matches(defaultPixel.pixel), remainingWork > 0 else { return nil }

    var alphaBounds = [(UInt8, UInt8)](repeating: (0, 255), count: steps.count)
    // Flat source-over has a single inverse interval. Group exit can depend
    // on an earlier saved backdrop as well as the current layer result.
    if !grouped {
      var low = observedAlpha, high = observedAlpha
      for index in steps.indices.reversed() {
        alphaBounds[index] = (low, high)
        let step = steps[index]
        for influence in step.foreground.reversed() {
          guard case .raster(let known) = influence else { return nil }
          (low, high) = maskAlphaLimits(lower: low, upper: high, sibling: known.coveredAlpha)
          guard low <= high else { return nil }
        }
        // An editable mask can contribute anything from zero through its maximum
        // alpha. Use the maximum to find the least viable incoming alpha.
        let maximum = step.raster.coveredAlpha
        (low, _) = unscaleMaskAlpha(lower: max(0, Int(low) - maximum), upper: 255 - maximum,
          by: 255 - maximum)
        guard low <= high else { return nil }
      }
      guard (Int(low)...Int(high)).contains(RGB8RasterSample.byte(backdrop.pixel.a)) else { return nil }
    }

    let options = steps.map { step in
      let preferred = Int(step.preferred)
      return (0...step.raster.coveredAlpha).compactMap { candidate -> MaskStackChoice? in
        guard let possible = step.raster.coverageLimits(lowerAlpha: candidate, upperAlpha: candidate)
        else { return nil }
        let coverage = min(possible.upperBound, max(step.preferred, possible.lowerBound))
        return .init(coverage: coverage, alpha: candidate, distance: abs(Int(coverage) - preferred))
      }.sorted { a, b in
        a.distance != b.distance ? a.distance < b.distance : a.coverage < b.coverage
      }
    }

    var candidates = [Int](repeating: 0, count: steps.count)
    var selected = [UInt8](repeating: 0, count: steps.count)
    var pixels = [MaskStackPixel](repeating: backdrop, count: steps.count)
    var costs = [Int](repeating: 0, count: steps.count)
    var limit = 1
    let workFloor = max(0, remainingWork - 256 * 256)
    while remainingWork > workFloor {
      var index = 0
      var nextLimit = Int.max
      while index >= 0, remainingWork > workFloor {
        let option = candidates[index]
        let choices = options[index]
        if option == choices.count {
          candidates[index] = 0
          index -= 1
          continue
        }
        let choice = choices[option]
        let cost = costs[index] + choice.distance
        if cost > limit {
          nextLimit = min(nextLimit, cost)
          candidates[index] = 0
          index -= 1
          continue
        }
        candidates[index] += 1
        remainingWork -= 1
        let pixel = steps[index].over(pixels[index], alpha: choice.alpha)
        let alpha = RGB8RasterSample.byte(pixel.pixel.a)
        let bounds = alphaBounds[index]
        guard Int(bounds.0) <= alpha, alpha <= Int(bounds.1) else { continue }
        selected[index] = choice.coverage
        if index + 1 == steps.count {
          if matches(pixel.pixel) { return selected }
        } else {
          index += 1
          pixels[index] = pixel
          costs[index] = cost
        }
      }
      guard nextLimit != Int.max else { return nil }
      limit = nextLimit
    }
    return nil
  }

  private enum MaskStackLayer {
    case editable(Int)
    case known(MergedAlphaOverlap)
    case beginGroup
    case endGroup(Renderer.RGB8PassThroughStack.Attenuation, LayerMaskSampler?)
  }

  private static func retainMultipleSelectionMasks(_ merged: PSDChannelReader, hasAlpha: Bool,
    indices: [Int], visible: [Int], document: inout CraftDocument, paging: PSDRasterPaging.Context?,
    remainingHeapBytes: Int, operations: [Renderer.RGB8PassThroughStack.Operation]? = nil
  ) throws {
    var targets = indices.compactMap { MergedSelectionTarget(layer: document.layers[$0], document: document) }
    guard targets.count == indices.count, let window = try LayerLayout.union(targets.map(\.crop))
    else { return }
    let slots = Dictionary(uniqueKeysWithValues: indices.enumerated().map { ($1, $0) })
    var stack: [MaskStackLayer] = []
    for operation in operations ?? [.rasters(visible.indices)] {
      switch operation {
      case .beginGroup:
        stack.append(.beginGroup)
      case .endGroup(let attenuation):
        stack.append(.endGroup(attenuation, try attenuation.mask(in: document, region: window)))
      case .rasters(let positions):
        for position in positions {
          let index = visible[position]
          if let slot = slots[index] {
            stack.append(.editable(slot))
            continue
          }
          let layer = document.layers[index]
          guard case .raster(let pixels) = layer.content, layer.video == nil else { return }
          let bounds = IntRect(x: layer.x, y: layer.y, width: pixels.width, height: pixels.height)
            .clipped(toWidth: document.width, height: document.height)
          guard bounds.x < window.x + window.width, bounds.x + bounds.width > window.x,
            bounds.y < window.y + window.height, bounds.y + bounds.height > window.y
          else { continue }
          guard hasKnownRecoveryMask(layer, in: document, integerNormalRaster: true) else { return }
          let mask = try LayerMaskSampler.make(layer: layer, document: document, pixelRegion: nil, vectorViewport: window)
          let sample = MergedAlphaOverlap(region: bounds, layerX: layer.x, layerY: layer.y, pixels: pixels,
            opacity: NormalLayerComposite.clippingOpacity(layer.opacity, depth: .u8), mask: mask)
          stack.append(.known(sample))
        }
      }
    }

    let bytes = targets.map { storageBytes(width: $0.crop.width, height: $0.crop.height) }
    if let paging {
      guard paging.backing.hasCapacity(for: bytes.reduce(0, +)) else { return }
      for size in bytes {
        guard (try? paging.admitRaster(bytes: size)) != nil else { return }
      }
    } else {
      guard bytes.reduce(0, +) <= remainingHeapBytes else { return }
    }

    let writers = try targets.map { try MaskCorrectionWriter(crop: $0.crop, backing: paging?.backing) }
    let masks = try targets.map {
      try LayerMaskSampler.make(layer: $0.layer, document: document, pixelRegion: nil, vectorViewport: $0.crop)
    }
    let opacities = targets.map { NormalLayerComposite.clippingOpacity($0.layer.opacity, depth: .u8) }
    let bottom = window.y + window.height
    let colorPlanes = try merged.detachMergedRGBPlanes(height: document.height, rows: window.y..<bottom)
    if hasAlpha { try merged.discardRows(window.y) }

    // Spend the search budget only at pixels whose path-derived color and alpha
    // disagree with the saved preview. Stream all process planes either way.
    var remainingWork = max(256 * 256, min(256 * 256 * 64, window.width * window.height * 16))
    for y in window.y..<bottom {
      try Task.checkCancellation()
      let rgb = try colorPlanes.map { try $0.nextRow() }
      let alpha = try hasAlpha ? merged.nextRow() : nil
      var rows: [Int: MaskCorrectionRow] = [:]
      for x in window.x..<(window.x + window.width) {
        guard remainingWork > 0, targets.contains(where: { $0.crop.contains(x, y) }) else { continue }
        var backdrop = MaskStackPixel()
        var steps: [MaskStackStep] = []
        for layer in stack {
          switch layer {
          case .known(let overlap):
            guard let pixel = overlap.sample(x: x, y: y)?.pixel else { continue }
            let sample = RGB8RasterSample(pixel, opacity: overlap.opacity)
            if operations == nil, sample.coveredAlpha == 255 {
              // Earlier layers cannot influence any observed channel.
              steps.removeAll(keepingCapacity: true)
              backdrop.pixel = sample.over(.clear)
            } else if steps.isEmpty {
              backdrop.apply(.raster(sample))
            } else if sample.coveredAlpha > 0 {
              steps[steps.count - 1].foreground.append(.raster(sample))
            }
          case .beginGroup, .endGroup:
            let influence: MaskStackInfluence
            if case .endGroup(let attenuation, let sampler) = layer {
              influence = .endGroup(attenuation.weight(atX: x, y: y, mask: sampler))
            } else {
              influence = .beginGroup
            }
            if steps.isEmpty {
              backdrop.apply(influence)
            } else {
              steps[steps.count - 1].foreground.append(influence)
            }
          case .editable(let index):
            let target = targets[index]
            guard target.crop.contains(x, y) else { continue }
            let pixel = target.raster.pixel(x: x - target.layer.x, y: y - target.layer.y)
            let sample = RGB8RasterSample(pixel, opacity: opacities[index])
            guard sample.coveredAlpha > 0 else { continue }
            let coverage = masks[index]?.coverage(x: Double(x) + 0.5, y: Double(y) + 0.5) ?? 1
            steps.append(.init(target: index, raster: sample, preferred: UInt8(RGB8RasterSample.byte(coverage))))
          }
        }
        guard !steps.isEmpty else { continue }
        let expected = SIMD3(Int(rgb[0][x]), Int(rgb[1][x]), Int(rgb[2][x]))
        guard let solved = closestStackedMaskBytes(steps, backdrop: backdrop, expected: expected,
          observedAlpha: alpha?[x] ?? 255, remainingWork: &remainingWork, grouped: operations != nil)
        else { continue }
        for (step, value) in zip(steps, solved) where value != step.preferred {
          let crop = targets[step.target].crop
          rows[step.target, default: MaskCorrectionRow(width: crop.width)]
            .set(value, column: x - crop.x)
        }
      }
      for (slot, writer) in writers.enumerated() { try writer.accept(rows[slot], canvasY: y) }
    }

    for plane in colorPlanes { try plane.discardRemaining() }
    for index in targets.indices where writers[index].hasSamples || targets[index].opaqueRaster != nil {
      try targets[index].apply(writers[index].output.finish(), containsIntervals: true, to: &document.layers[indices[index]])
    }
    if !hasAlpha { document.sourceMetadata?[PSDAuxiliaryChannels.opaqueRGB8PreviewKey] = Data([1]) }
  }

  /// Recover the mask where an editable raster contributes to the saved process
  /// preview. For an overlapping raster, keep the range of possible samples.
  private static func retainMergedSelectionMask(_ merged: PSDChannelReader, hasAlpha: Bool,
    document: inout CraftDocument,
    paging: PSDRasterPaging.Context?, remainingHeapBytes: Int
  ) throws {
    guard !PSDArtboards.keys.contains(where: { document.sourceMetadata?["psdGlobal_" + $0] != nil }),
      !document.layers.contains(where: { layer in PSDArtboards.keys.contains { layer.sourceTags?[$0] != nil } })
    else { return }
    if let stack = Renderer.passThroughRGB8RasterStack(document) {
      var projected = stack.document
      if stack.hasGroupOpacity {
        let targets = projected.layers.indices.filter { projected.layers[$0].vectorMask?.importedCoverage?.extent != nil }
        if !targets.isEmpty {
          try retainMultipleSelectionMasks(merged, hasAlpha: hasAlpha, indices: targets,
            visible: Array(projected.layers.indices), document: &projected, paging: paging,
            remainingHeapBytes: remainingHeapBytes, operations: stack.operations)
        }
        if !hasAlpha { projected.sourceMetadata?[PSDAuxiliaryChannels.opaqueRGB8PreviewKey] = Data([1]) }
      } else {
        try retainFlatSelectionMasks(merged, hasAlpha: hasAlpha, document: &projected, paging: paging,
          remainingHeapBytes: remainingHeapBytes)
      }
      for (index, layer) in zip(stack.indices, projected.layers) {
        document.layers[index].mask = layer.mask
        document.layers[index].vectorMask = layer.vectorMask
      }
      document.sourceMetadata = projected.sourceMetadata
    } else {
      try retainFlatSelectionMasks(merged, hasAlpha: hasAlpha, document: &document, paging: paging,
        remainingHeapBytes: remainingHeapBytes)
    }
  }

  private static func retainFlatSelectionMasks(_ merged: PSDChannelReader, hasAlpha: Bool,
    document: inout CraftDocument, paging: PSDRasterPaging.Context?, remainingHeapBytes: Int
  ) throws {
    let visible = document.layers.indices.filter { document.layers[$0].visible && document.layers[$0].opacity > 0 }
    let candidates = visible.filter { document.layers[$0].vectorMask?.importedCoverage?.extent != nil }
    let integerNormalRaster = Renderer.usesIntegerNormalRasterComposite(document)
    if candidates.count > 2, integerNormalRaster {
      try retainMultipleSelectionMasks(merged, hasAlpha: hasAlpha, indices: candidates, visible: visible,
        document: &document, paging: paging, remainingHeapBytes: remainingHeapBytes)
      return
    }
    if candidates.count == 2, integerNormalRaster {
      try retainPairedSelectionMasks(merged, hasAlpha: hasAlpha, indices: candidates, visible: visible,
        document: &document, paging: paging, remainingHeapBytes: remainingHeapBytes)
      return
    }
    guard candidates.count == 1, let index = candidates.first,
      var target = MergedSelectionTarget(layer: document.layers[index], document: document)
    else { return }
    let layer = target.layer, raster = target.raster, crop = target.crop
    let opaqueTarget = try raster.isOpaque()
    let targetOpacity = NormalLayerComposite.clippingOpacity(layer.opacity, depth: .u8)
    let targetHasReducedAlpha = !opaqueTarget || targetOpacity != 255
    guard !targetHasReducedAlpha || integerNormalRaster else { return }
    let siblings = visible.filter { $0 != index }
    let right = crop.x + crop.width
    let bottom = crop.y + crop.height
    var lowerOverlaps: [MergedAlphaOverlap] = []
    var upperOverlaps: [MergedAlphaOverlap] = []
    for sibling in siblings {
      let other = document.layers[sibling]
      guard other.parentID == nil, !other.isClipped, other.style == nil, other.affine == nil,
        other.warp == nil, other.smartFilters == nil, other.smartObject == nil,
        case .raster(let pixels) = other.content
      else { return }
      let bounds = IntRect(x: other.x, y: other.y, width: pixels.width, height: pixels.height)
        .clipped(toWidth: document.width, height: document.height)
      let left = max(bounds.x, crop.x), top = max(bounds.y, crop.y)
      let intersection = IntRect(x: left, y: top, width: min(bounds.x + bounds.width, right) - left,
        height: min(bounds.y + bounds.height, bottom) - top)
      if intersection.width > 0 && intersection.height > 0 {
        let alphaIsKnown = other.blendMode == .normal && pixels.depth == .u8
          && hasKnownRecoveryMask(other, in: document, integerNormalRaster: integerNormalRaster) && other.video == nil
          && other.shape == nil && other.sourceProjection == nil
        let mask = try alphaIsKnown
          ? LayerMaskSampler.make(layer: other, document: document, pixelRegion: nil, vectorViewport: intersection)
          : nil
        let overlap = MergedAlphaOverlap(region: intersection, layerX: other.x, layerY: other.y,
          pixels: alphaIsKnown ? pixels : nil, opacity: NormalLayerComposite.clippingOpacity(other.opacity, depth: .u8),
          mask: mask)
        if sibling < index { lowerOverlaps.append(overlap) }
        else { upperOverlaps.append(overlap) }
      }
    }
    let constrained = !hasAlpha || targetHasReducedAlpha || !lowerOverlaps.isEmpty || !upperOverlaps.isEmpty
    let canRefineUsingColor = constrained && integerNormalRaster
      && lowerOverlaps.allSatisfy { $0.pixels != nil } && upperOverlaps.allSatisfy { $0.pixels != nil }
    guard hasAlpha || (canRefineUsingColor && !lowerOverlaps.isEmpty) else { return }
    let cost = storageBytes(width: crop.width, height: crop.height)
    if let paging {
      guard paging.backing.hasCapacity(for: cost), (try? paging.admitRaster(bytes: cost)) != nil else { return }
    } else {
      guard cost <= remainingHeapBytes else { return }
    }
    let colorPlanes: [PSDChannelReader]
    if canRefineUsingColor {
      colorPlanes = try merged.detachMergedRGBPlanes(height: document.height, rows: crop.y..<bottom)
    } else {
      colorPlanes = []
      try merged.discardRows(3 * document.height)
    }
    func clearRows(_ count: Int) throws -> Bool {
      for _ in 0..<count {
        try Task.checkCancellation()
        guard try merged.nextRow().allSatisfy({ $0 == 0 }) else { return false }
      }
      return true
    }
    let validateExterior = hasAlpha && siblings.isEmpty
    if validateExterior {
      guard try clearRows(crop.y) else {
        for plane in colorPlanes { try plane.discardRemaining() }
        return
      }
    } else if hasAlpha {
      try merged.discardRows(crop.y)
    }
    var outsideClear = true
    func nextCropRow() throws -> [UInt8] {
      let row = try merged.nextRow()
      if validateExterior,
        (!row[..<crop.x].allSatisfy({ $0 == 0 }) || !row[right...].allSatisfy({ $0 == 0 })) {
        outsideClear = false
      }
      return Array(row[crop.x..<right])
    }
    var hasInformation = !constrained
    var containsIntervals = false
    func nextPlanes(_ localY: Int) throws -> [[UInt8]] {
      let row = try hasAlpha ? nextCropRow() : nil
      let y = crop.y + localY
      var limits: (lower: [UInt8], upper: [UInt8])
      if let row {
        guard constrained else { return [row] }
        limits = layerAlphaLimits(row, canvasY: y, crop: crop,
          below: lowerOverlaps, above: upperOverlaps)
      } else {
        limits = ([UInt8](repeating: 0, count: crop.width), [UInt8](repeating: 255, count: crop.width))
      }
      if hasAlpha, targetHasReducedAlpha {
        for column in limits.lower.indices {
          let pixel = raster.pixel(x: crop.x + column - layer.x, y: y - layer.y)
          let alpha = Int((pixel.a * 255).rounded())
          let opacityRange = unscaleMaskAlpha(lower: Int(limits.lower[column]),
            upper: Int(limits.upper[column]), by: targetOpacity)
          let maskRange = unscaleMaskAlpha(lower: Int(opacityRange.0), upper: Int(opacityRange.1), by: alpha)
          (limits.lower[column], limits.upper[column]) = maskRange.0 <= maskRange.1 ? maskRange : (0, 255)
        }
      }
      if !colorPlanes.isEmpty {
        let rgb = try colorPlanes.map { try $0.nextRow() }
        for column in limits.lower.indices {
          let low = limits.lower[column], high = limits.upper[column]
          guard low < high else { continue }
          let x = crop.x + column
          let expected = SIMD3(rgb[0][x], rgb[1][x], rgb[2][x])
          if let range = maskAlphaLimitsMatchingRGB(low...high,
            raster: raster.pixel(x: x - layer.x, y: y - layer.y), opacity: layer.opacity,
            expected: expected, x: x, y: y, observedAlpha: row?[column],
            below: lowerOverlaps, above: upperOverlaps) {
            limits.lower[column] = range.lowerBound
            limits.upper[column] = range.upperBound
          }
        }
      }
      for (low, high) in zip(limits.lower, limits.upper) {
        hasInformation = hasInformation || low != 0 || high != 255
        containsIntervals = containsIntervals || low != high
      }
      return [limits.lower, limits.upper, limits.lower]
    }
    let samples: Surface
    if let paging {
      samples = try PSDRasterPaging.layer(width: crop.width, height: crop.height,
        depth: .u8, components: constrained ? 3 : 1, fill: .black, mask: !constrained, context: paging,
        rows: nextPlanes)
    } else {
      var surface = try Surface(width: crop.width, height: crop.height, fill: .black)
      for y in 0..<surface.height {
        try Task.checkCancellation()
        let planes = try nextPlanes(y)
        for x in 0..<surface.width {
          let low = planes[0][x]
          let high = constrained ? planes[1][x] : low
          if low != 0 || high != 0 {
            let lower = Float(low) / 255
            surface.setPixel(x: x, y: y, Pixel(lower, Float(high) / 255, lower))
          }
        }
      }
      samples = surface
    }
    for plane in colorPlanes { try plane.discardRemaining() }
    if validateExterior {
      guard outsideClear, try clearRows(document.height - bottom) else { return }
    }
    guard hasInformation || target.opaqueRaster != nil else { return }
    try target.apply(samples, containsIntervals: containsIntervals, to: &document.layers[index])
    if !hasAlpha { document.sourceMetadata?[PSDAuxiliaryChannels.opaqueRGB8PreviewKey] = Data([1]) }
  }

  /// Editable layer documents whose process preview can be omitted.
  public static func canOmitMergedImage(_ doc: CraftDocument) -> Bool {
    doc.colorMode == .rgb && doc.inkMode == nil && doc.restrictedMode == nil
      && !doc.isChannelOnly && !doc.layers.isEmpty
  }

  public static func writeRasterLayers(
    _ doc: CraftDocument, compression: PSDCompression = .zipPrediction,
    format: PSDFileFormat = .psd, compositeCompression: PSDCompression = .raw,
    maximumBytes: Int = maximumInputBytes, maximizeCompatibility: Bool = true
  ) throws -> Data {
    guard (1...maximumInputBytes).contains(maximumBytes) else {
      throw CraftError.invalid("Invalid Photoshop Data output budget.")
    }
    let output = PSDOutput(maximumBytes: maximumBytes)
    try writeRasterLayers(doc, compression: compression, format: format,
      compositeCompression: compositeCompression, output: output, maximizeCompatibility: maximizeCompatibility)
    return output.data
  }

  /// Atomic native file output using the same serialization as API Data responses.
  public static func writeRasterLayers(
    _ doc: CraftDocument, to url: URL, compression: PSDCompression = .zipPrediction,
    format: PSDFileFormat = .psd, compositeCompression: PSDCompression = .raw,
    maximizeCompatibility: Bool = true
  ) throws {
    let maximumBytes=format == .psd ? maximumPSDFileBytes:maximumFileBytes
    let file = try AtomicFileWriter(to: url, maximumBytes: maximumBytes)
    try writeRasterLayers(
      doc, compression: compression, format: format,
      compositeCompression: compositeCompression, output: PSDOutput(file: file,maximumBytes:maximumBytes),
      maximizeCompatibility: maximizeCompatibility)
    try file.commit()
  }

  static func writeRasterLayers(
    _ doc: CraftDocument, compression: PSDCompression, format: PSDFileFormat,
    compositeCompression requestedCompositeCompression: PSDCompression = .raw,
    output: PSDOutput, includeComposite: Bool = true, maximizeCompatibility: Bool = true
  ) throws {
    try Task.checkCancellation()
    try doc.validate()
    // Resolve native sources to their embedded PSB data before the parent
    // container writer reserves its frame. The conversion can call this method.
    let linkedSources = try doc.requiresSmartObjectArchive ? PSDSmartObjects.linkedData(doc) : nil
    try writeContainer(doc, compression: compression, format: format,
      compositeCompression: requestedCompositeCompression, output: output,
      includeComposite: includeComposite, maximizeCompatibility: maximizeCompatibility,
      linkedSources: linkedSources)
  }

  private static func embeddedPreviewEncodings(_ doc: CraftDocument) -> [(compression: PSDCompression, maximizeCompatibility: Bool)] {
    var encodings: [(PSDCompression, Bool)] = [(.raw, true), (.rle, true)]
    if canOmitMergedImage(doc) { encodings.append((.rle, false)) }
    return encodings
  }

  package static func writeFileBackedEmbeddedSmartObject(_ doc: CraftDocument) throws -> FileBackedSource {
    try Task.checkCancellation()
    try doc.validate()
    let linkedSources = try doc.requiresSmartObjectArchive ? PSDSmartObjects.linkedData(doc) : nil
    let limit = SmartObject.maximumFileBackedSourceBytes
    return try FileBackedSource.writing(maximumBytes: limit) { url in
      for encoding in embeddedPreviewEncodings(doc) {
        let file = try AtomicFileWriter(to: url, maximumBytes: limit)
        let output = PSDOutput(file: file, maximumBytes: limit)
        do {
          try writeContainer(doc, compression: .zipPrediction, format: .psb,
            compositeCompression: encoding.compression, output: output, includeComposite: true,
            maximizeCompatibility: encoding.maximizeCompatibility, linkedSources: linkedSources)
          try file.commit()
          return
        } catch where output.exceededByteLimit {
          file.discard()
        }
      }
      throw CraftError.unsupported("Generated PSB exceeds the file-backed embedded source limit.")
    }
  }

  /// Prefer its complete composite whenever possible and retain all layer data
  /// when an eligible child needs the compatibility-off representation.
  static func writeEmbeddedSmartObject(_ doc: CraftDocument,
    maximumBytes: Int = SmartObject.maximumArchive95SourceBytes) throws -> Data {
    try Task.checkCancellation()
    try doc.validate()
    let linkedSources = try doc.requiresSmartObjectArchive ? PSDSmartObjects.linkedData(doc) : nil
    let encodings = embeddedPreviewEncodings(doc)
    var capacities = [min(maximumBytes, SmartObject.maximumSourceBytes)]
    if maximumBytes > SmartObject.maximumSourceBytes { capacities.append(maximumBytes) }
    for capacity in capacities {
      for encoding in encodings {
        let output = PSDOutput(maximumBytes: capacity)
        do {
          try writeContainer(doc, compression: .zipPrediction, format: .psb,
            compositeCompression: encoding.compression, output: output, includeComposite: true,
            maximizeCompatibility: encoding.maximizeCompatibility, linkedSources: linkedSources)
          return output.data
        } catch where output.exceededByteLimit {
          // Retry only an overflow of this writer. Validation, corruption and
          // cancellation always propagate through the same transaction.
        }
      }
    }
    let limit = maximumBytes <= SmartObject.maximumSourceBytes ? 64 : 256
    throw CraftError.unsupported("PSD embedded source exceeds \(limit) MiB.")
  }

  private struct MergedWritePlan {
    let document: CraftDocument
    let compression: PSDCompression
    let maximizeCompatibility: Bool
    let transparency: Bool
    let whiteMatte: Bool
    let depth: Int
    let colorChannels: Int
    let auxiliaryChannels: [AlphaChannel]
    let gray32: PSDGray32CompositeRows?
    let grayInteger: GrayscaleNormalComposite?
    let opaqueProcess: NativeModeRaster?
  }

  private static func writeContainer(
    _ source: CraftDocument, compression: PSDCompression, format: PSDFileFormat,
    compositeCompression requestedCompositeCompression: PSDCompression, output: PSDOutput,
    includeComposite: Bool, maximizeCompatibility: Bool, linkedSources: [Data]?
  ) throws {
    // Release the layer-serialization frame before rendering any merged rows.
    guard let plan = try writeContainerSections(source, compression: compression, format: format,
      compositeCompression: requestedCompositeCompression, output: output, includeComposite: includeComposite,
      maximizeCompatibility: maximizeCompatibility, linkedSources: linkedSources) else { return }
    try writeMergedImage(plan, format: format, to: output)
  }

  @inline(never)
  private static func writeContainerSections(
    _ source: CraftDocument, compression: PSDCompression, format: PSDFileFormat,
    compositeCompression requestedCompositeCompression: PSDCompression, output: PSDOutput,
    includeComposite: Bool, maximizeCompatibility: Bool, linkedSources: [Data]?
  ) throws -> MergedWritePlan? {
    let doc = try includeComposite ? PSDMaskExport.preparingFeatheredGridMasks(source) : source
    // Photoshop rejects ZIP markers in the final Image Data section.
    // Preserve RLE and raw requests, and retain Bitmap's predictor validation.
    let compositeCompression: PSDCompression
    switch requestedCompositeCompression {
    case .zip: compositeCompression = .raw
    case .zipPrediction where doc.colorMode != .bitmap: compositeCompression = .raw
    default: compositeCompression = requestedCompositeCompression
    }
    if !maximizeCompatibility, !includeComposite || !canOmitMergedImage(doc) {
      throw CraftError.unsupported("Disabling Maximize Compatibility currently requires an editable RGB PSD or PSB document.")
    }
    let unmanagedColorMetadata=try PSDColorMetadata.unmanagedRGBOutput(doc)
    let exportedLight = try PSDGlobalLight.exportLight(doc)
    guard doc.variables == nil else { throw CraftError.unsupported("Save the editable variables and data sets in Photato format. Export a data-set variation to create a PSD without template definitions.") }
    guard doc.videoTimeline == nil else { throw CraftError.unsupported("Editable video requires Photato format; PSD video interchange remains unavailable.") }
    guard doc.animation == nil else { throw CraftError.unsupported("Editable animation requires Photato format; PSD animation interchange remains unavailable.") }
    if doc.isChannelOnly {
      guard includeComposite else{throw CraftError.unsupported("A channel-only document requires its saved mask planes.")}
      try PSDMultichannelStorage.write(doc,format:format,compression:compositeCompression,to:output)
      return nil
    }
    if case .multichannel = doc.inkMode {
      guard includeComposite else { throw CraftError.unsupported("Multichannel Photoshop files require their ink planes.") }
      try PSDMultichannelStorage.write(doc, format: format, compression: compositeCompression, to: output)
      return nil
    }
    guard doc.inkMode == nil else { throw CraftError.unsupported("Editable Duotone PSD/PSB interchange is still being implemented. Save as Photato to retain ink curves.") }
    if doc.restrictedMode != nil {
      guard includeComposite else { throw CraftError.unsupported("Restricted Photoshop files require their merged index/bit plane.") }
      try PSDRestrictedStorage.write(doc, format: format, compression: compositeCompression, to: output)
      return nil
    }
    try PSDModeStorage.validateExport(doc)
    guard !doc.hasFrames else { throw CraftError.unsupported("Editable frame PSD/PSB interchange is not implemented. Save as Photato or export a rendered image.") }
    guard includeComposite || !doc.hasArtboards else { throw CraftError.unsupported("Editable artboard TIFF interchange remains unqualified. Save as Photato, PSD or PSB.") }
    let artboardOutput = try PSDArtboards.prepare(doc)
    let compOutput = try PSDLayerComps.prepare(doc)
    let auxiliaryChannels=PSDAuxiliaryChannels.all(doc)
    guard includeComposite || auxiliaryChannels.isEmpty else {throw CraftError.unsupported("Auxiliary channel export requires complete PSD/PSB merged planes; TIFF mapping remains separate.")}
    guard !doc.layers.isEmpty, doc.width <= format.maximumDimension,
      doc.height <= format.maximumDimension
    else {
      throw CraftError.unsupported(
        "Photoshop export requires an editable layer and dimensions within the selected format's limit."
      )
    }
    let depth = doc.depth == .u8 ? 8 : doc.depth == .u16 ? 16 : 32
    let colorChannels = doc.colorMode.componentCount
    let gray32Composite = try includeComposite && maximizeCompatibility ? PSDGray32CompositeRows(doc) : nil
    let grayIntegerComposite = try includeComposite && maximizeCompatibility
      ? doc.modeDescriptor.flatMap { try GrayscaleNormalComposite(doc, descriptor: $0) } : nil
    let importedOpaqueMatte = doc.sourceMetadata?[opaqueRGB32PreviewMatteKey]?.first
    let preservesOpaqueRGB32: Bool
    if importedOpaqueMatte != nil {
      if RasterStackPreview.hasHierarchy(doc), supportsStoredRGB32NormalLayers(doc) {
        preservesOpaqueRGB32 = try RGB32HierarchyRenderer.hasOpaqueRasterBackdrop(doc)
      } else {
        let base = mergedRGB32Rasters(in: doc).first
        preservesOpaqueRGB32 = try RGB32NormalRenderer.hasOpaqueBase(base?.layer, document: doc)
      }
    } else {
      preservesOpaqueRGB32 = false
    }
    // A single aligned opaque CMYK layer is already the merged print
    // composite. A flattened Lab Background also owns the exact native preview.
    let opaqueProcess: NativeModeRaster?
    if includeComposite, doc.layers.count == 1, let layer = doc.layers.first,
      doc.colorMode == .cmyk || (doc.colorMode == .lab && layer.isBackground),
      InkModeInput.isAlignedRaster(layer, in: doc), let native = layer.nativeMode, native.isOpaque {
      opaqueProcess = native
    } else {
      opaqueProcess = nil
    }
    let mergedTransparency: Bool
    if let grayIntegerComposite {
      mergedTransparency = try grayIntegerComposite.hasTransparency()
      guard colorChannels + auxiliaryChannels.count + (mergedTransparency ? 1 : 0) <= 56 else {
        throw CraftError.unsupported("The grayscale image and its saved channels exceed Photoshop's 56-channel limit.")
      }
    } else if opaqueProcess != nil, doc.layers.first?.isBackground == true {
      guard colorChannels + auxiliaryChannels.count <= 56 else {
        throw CraftError.unsupported("The process image and its saved channels exceed Photoshop's 56-channel limit.")
      }
      mergedTransparency = false
    } else {
      mergedTransparency = try maximizeCompatibility && !preservesOpaqueRGB32
        && gray32Composite?.hasOpaqueBackground != true && PSDAuxiliaryChannels.mergedTransparency(doc)
    }
    let vectorPreviewLayerIDs: Set<UUID> = if includeComposite, maximizeCompatibility {
      if let pair = MergedRGB32RasterPair(in: doc) {
        Set(pair.previewLayers(in: doc, preserveMeasuredPreview: preservesOpaqueRGB32
          || RGB32NormalRenderer.Arithmetic.observed(in: doc) != nil))
      } else if mergedTransparency {
        Set(mergedRGB32VectorSources(in: doc).compactMap { candidate in
          candidate.vector.savedCoverage(in: doc)?.hasPartialRGB32Samples == true ? candidate.source.layer.id : nil
        })
      } else { [] }
    } else { [] }
    let exportSpace = try doc.modeDescriptor.flatMap { CGColorSpace(iccData: $0.profile as CFData) } ?? ColorManagement.space(for: doc)
    var entries: [(Layer, Int)] = []
    let indexedChildren = Dictionary(grouping: doc.layers, by: \.parentID)
    func collect(_ parent: UUID?) {
      for layer in indexedChildren[parent] ?? [] {
        if let group = layer.group {
          var marker = Layer(name: "</Layer group>", content: .group(GroupContent()))
          marker.sourceTags = ["PhLF": layer.sourceTags?["PhLF"] ?? Data([1])]
          entries.append((marker, 3))
          collect(layer.id)
          entries.append((layer, group.expanded ? 1 : 2))
        } else {
          entries.append((layer, 0))
        }
      }
    }
    collect(nil)
    entries = try entries.map { original, section in
      var layer = original
      if compOutput.layerIDs[layer.id] != nil {
        if layer.sourceTags == nil { layer.sourceTags = [:] }
        layer.sourceTags?["shmd"] = compOutput.tags[layer.id]
      }
      let preview: Layer
      if case .text = layer.content { preview = try PSDText.preview(layer,in:doc) }
      else if layer.shape != nil { preview = try PSDLiveShape.prepared(layer, in: doc) }
      else { preview = layer.smartObject == nil ? layer : try PSDSmartObjects.bakedPreview(layer,in:doc) }
      return (try PSDMaskExport.prepared(preview),section)
    }
    try output.text("8BPS")
    try output.n(format.rawValue, 2)
    try output.append(Data(repeating: 0, count: 6))
    try output.n(colorChannels + (mergedTransparency ? 1:0) + auxiliaryChannels.count, 2)
    try output.n(doc.height, 4)
    try output.n(doc.width, 4)
    try output.n(depth, 2)
    try output.n(PSDModeStorage.code(doc.colorMode), 2)
    // Photoshop requires HDR toning metadata for both RGB32 and Gray32 files.
    // Retain the source block on re-export, as with existing RGB32 behavior.
    try output.section(
      depth == 32 && (doc.colorMode == .rgb || doc.colorMode == .grayscale)
        ? (doc.sourceMetadata?["psdColorModeData"].flatMap { $0.isEmpty ? nil : $0 }
          ?? PSDColorMetadata.defaultHDRToning()) : Data())
    // Embed the actual working profile, independently of original-source provenance.
    var resources = PSDWriter()
    let originalResources = doc.sourceMetadata?["psdResources"] ?? Data()
    let retainedResources = compOutput.layerIDs.isEmpty ? originalResources : try PSDImageResources.blocks(originalResources).filter { $0.id != 1065 }.reduce(into: Data()) { $0.append($1.raw) }
    let preserved = try PSDImageResources.preserved(retainedResources,preservingLayerLinks:true)
    resources.data = try PSDVanishingPoint.applying(to:preserved,document:doc)
    if !maximizeCompatibility { resources.data.append(PSDImageResources.versionInfo(hasRealMergedData: false)) }
    else if !vectorPreviewLayerIDs.isEmpty || preservesOpaqueRGB32 || RGB32NormalRenderer.Arithmetic.observed(in: doc) != nil
      || RGB32NormalRenderer.usesWhitePadding(doc) {
      resources.data.append(PSDImageResources.versionInfo(hasRealMergedData: true))
    }
    if let compResource = compOutput.resource { resources.data.append(compResource) }
    resources.data.append(try PSDAuxiliaryChannels.resources(doc,
      first: colorChannels + (mergedTransparency ? 1 : 0), leadingTransparency: mergedTransparency))
    if let metadata = try RasterMetadata.metadata(
      doc.sourceMetadata, width: doc.width, height: doc.height, resolution: doc.pixelsPerInch,
      linear: doc.depth == .f32, profileName: doc.hasNativeModeStorage ? doc.colorMode.title : ColorManagement.name(doc),
      isSRGB: exportSpace == (try RasterIO.colorSpace()), embedsProfile: includeComposite || doc.profileIsUntagged != true),
      let xmp = CGImageMetadataCreateXMPData(metadata, nil) as Data?
    {
      resources.data.append(PSDImageResources.block(1060, data: xmp))
    }
    guard doc.pixelsPerInch < 65536 else {
      throw CraftError.unsupported("PSD resolution exceeds its 16.16 fixed-point range.")
    }
    var resolution = PSDWriter()
    for _ in 0..<2 {
      resolution.n(Int((doc.pixelsPerInch * 65536).rounded()), 4)
      resolution.n(1, 2)
      resolution.n(1, 2)
    }
    resources.text("8BIM")
    resources.n(1005, 2)
    resources.n(0, 2)
    resources.section(resolution.data)
    if doc.profileIsUntagged == true { resources.data.append(PSDImageResources.block(1041, data: Data([1]))) }
    if doc.profileIsUntagged != true, let profile = doc.modeDescriptor?.profile ?? doc.workingICC ?? (exportSpace.copyICCData() as Data?) {
      resources.text("8BIM")
      resources.n(1039, 2)
      resources.n(0, 2)
      let data = profile as Data
      resources.section(data)
      if data.count % 2 != 0 { resources.n(0, 1) }
    }
    var pathID = 2000
    for saved in doc.paths ?? [] {
      let name = Data(
        (saved.name.data(using: .macOSRoman, allowLossyConversion: true) ?? Data("Path".utf8))
          .prefix(255))
      resources.text("8BIM")
      resources.n(saved.isWorkPath ? 1025 : pathID, 2)
      let bytes = saved.isWorkPath ? Data() : name
      resources.n(bytes.count, 1)
      resources.data.append(bytes)
      if (bytes.count + 1) % 2 != 0 { resources.n(0, 1) }
      let data = try PSDPaths.write(saved.path, width: doc.width, height: doc.height)
      resources.section(data)
      if data.count % 2 != 0 { resources.n(0, 1) }
      if !saved.isWorkPath { pathID += 1 }
    }
    try output.section(PSDGuides.applying(try PSDGlobalLight.applying(try PSDLayerLinks.applying(resources.data,entries:entries), document: doc),document:artboardOutput.guideDocument))
    guard entries.count <= Int(Int16.max) else {
      throw CraftError.invalid("PSD has too many layer records.")
    }
    let maskLength = try output.reserveLength(format.sectionLengthBytes)
    if depth != 8 {
      try output.n(0, format.sectionLengthBytes)
      try output.n(0, 4)
      try output.text(format.tagSignature(depth == 16 ? "Lr16" : "Lr32"))
      try output.text(depth == 16 ? "Lr16" : "Lr32")
    }
    let records = output
    let recordsLength = try output.reserveLength(format.sectionLengthBytes)
    let recordsStart = output.count
    var channelLengthOffsets: [[Int]] = []
    let maskPlans = try entries.map { layer, _ in
      try PSDMaskExport.plan(for: layer, in: doc, preservePartialInMergedAlpha: vectorPreviewLayerIDs.contains(layer.id))
    }
    // TIFF's external merged raster describes transparency with ExtraSamples and MTrn.
    // A negative PSD layer count would consume its first extra sample as opacity.
    try records.n(includeComposite && mergedTransparency ? -entries.count : entries.count, 2)
    for (index, entry) in entries.enumerated() {
      let (layer, section) = entry
      let maskPlan = maskPlans[index]
      let shapeTags = try layer.shape == nil ? [] : PSDLiveShape.write(layer, document: doc)
      let shapeBounds = try layer.shape?.renderBounds()
      let surface: Surface?
      let isFill: Bool
      isFill = layer.isCanvasFill
      if case .raster(let pixels) = layer.content, layer.affine == nil {
        surface = layer.usesEmptyRasterRecord ? nil : pixels
      } else if shapeBounds != nil {
        surface = nil
      } else if case .fill(let color) = layer.content {
        _ = try PSDSolidColor.write(color)
        surface = nil
      } else if case .gradientFill(let fill) = layer.content {
        _ = try PSDGradientFill.write(fill)
        surface = nil
      } else if case .patternFill(let fill) = layer.content {
        guard let pattern = doc.pattern(fill.patternID) else {
          throw CraftError.invalid("Missing embedded pattern.")
        }
        _ = try PSDPatternFill.write(fill, pattern: pattern)
        surface = nil
      } else if layer.isGroup {
        surface = nil
      } else if case .adjustment(.levels(let levels)) = layer.content {
        _ = try PSDLevels.write(levels)
        surface = nil
      } else if case .adjustment(.curves(let curves)) = layer.content {
        _ = try PSDCurves.write(curves)
        surface = nil
      } else if case .adjustment(.hueSaturation(let settings)) = layer.content {
        _ = try PSDHueSaturation.write(settings)
        surface = nil
      } else if case .adjustment(.gradientMap(let settings)) = layer.content {
        guard depth != 32 else {
          throw CraftError.unsupported(
            "Photoshop does not support editable Gradient Map layers in 32-bit documents. Export a flattened image or use an 8- or 16-bit document."
          )
        }
        _ = try PSDGradientMap.write(settings)
        surface = nil
      } else if case .adjustment(.invert) = layer.content {
        surface = nil
      } else if case .adjustment(.tonalSteps(let settings)) = layer.content {
        _ = try PSDTonalSteps.write(settings)
        surface = nil
      } else if case .adjustment(.colorLookup(let settings)) = layer.content {
        _ = try PSDColorLookup.write(settings); surface = nil
      } else if case .adjustment(.modern) = layer.content {
        throw CraftError.unsupported("Modern adjustment descriptors are not yet qualified for editable PSD/PSB. Save the Photato65 original or explicitly export a flattened copy.")
      } else if case .adjustment(.classic(let settings)) = layer.content {
        _ = try PSDClassicAdjustment.write(settings)
        surface = nil
      } else if case .adjustment(.colorBalance(let settings)) = layer.content {
        _ = try PSDColorBalance.write(settings)
        surface = nil
      } else {
        throw CraftError.unsupported(
          "PSD export currently preserves pixel layers, solid-color, gradient and pattern fills, Levels, Curves, Hue/Saturation, Color Balance, Threshold, Posterize, Gradient Map, groups and masks. Keep the .photato original; other live layers are not yet supported."
        )
      }
      let originX = isFill ? 0 : layer.x
      let originY = isFill ? 0 : layer.y
      let width = isFill ? doc.width : (shapeBounds?.width ?? surface?.width ?? 0)
      let height = isFill ? doc.height : (shapeBounds?.height ?? surface?.height ?? 0)
      try records.n(height == 0 ? 0 : originY, 4)
      try records.n(width == 0 ? 0 : originX, 4)
      try records.n(height == 0 ? 0 : originY + height, 4)
      try records.n(width == 0 ? 0 : originX + width, 4)
      let processChannels = Array(0..<colorChannels)
      // Photoshop stores the zero-sized delimiter and deep RGB folder
      // transparency channels first. These records have no colour samples.
      let alphaFirst = layer.usesEmptyRasterRecord
        || (depth != 8 && doc.colorMode == .rgb && layer.group?.passThrough == true)
      let processAndAlpha = alphaFirst
        ? [-1] + processChannels : processChannels + (layer.isBackground ? [] : [-1])
      let channelIDs = section == 3 ? [-1] + processChannels : processAndAlpha + maskPlan.channels.map(\.id)
      try records.n(channelIDs.count, 2)
      var lengths: [Int] = []
      for id in channelIDs {
        try records.n(id, 2)
        lengths.append(try records.reserveLength(format.sectionLengthBytes))
      }
      channelLengthOffsets.append(lengths)
      try records.text("8BIM")
      let blendKey =
        section != 3 && layer.group?.passThrough == true
        ? "pass" : keys[BlendMode.allCases.firstIndex(of: layer.blendMode) ?? 0]
      try records.text(blendKey)
      try records.n(Int((unit(layer.opacity) * 255).rounded()), 1)
      try records.n(layer.isClipped ? 1 : 0, 1)
      let pixelCacheFlags: Int
      switch layer.content {
      case .adjustment, .shape: pixelCacheFlags = 24
      default: pixelCacheFlags = section == 3 ? 24 : 0
      }
      try records.n((layer.visible ? 0 : 2) | (layer.protection.locksTransparency ? 1 : 0) | pixelCacheFlags, 1)
      try records.n(0, 1)
      var extra = PSDWriter()
      extra.section(maskPlan.data)
      extra.section(PSDBlendIf.write(section == 3 ? nil : layer.style?.blendIf))
      let name = Data(layer.name.utf8.prefix(255))
      extra.n(name.count, 1)
      extra.data.append(name)
      for _ in 0..<((4 - (name.count + 1) % 4) % 4) { extra.n(0, 1) }
      let unicode = Array(layer.name.utf16)
      var text = PSDWriter()
      text.n(unicode.count, 4)
      for unit in unicode { text.n(Int(unit), 2) }
      extra.text("8BIM")
      extra.text("luni")
      extra.section(text.data)
      if section != 0 {
        var divider = PSDWriter()
        divider.n(section, 4)
        if section != 3 {
          divider.text("8BIM")
          divider.text(blendKey)
        }
        extra.text("8BIM")
        extra.text("lsct")
        extra.section(divider.data)
      }
      if let (key,data) = artboardOutput.layers[layer.id] {
        extra.text(format.tagSignature(key)+key)
        extra.section(data,lengthBytes:format.tagLengthBytes(key))
        if data.count%2 != 0 { extra.n(0,1) }
      }
      if section != 3 {
        extra.text("8BIM")
        extra.text("clbl")
        extra.section(Data([layer.clipsBlendAsGroup ? 1 : 0, 0, 0, 0]))
        if let knockout = layer.style?.knockout {
          extra.text("8BIMknko"); extra.section(Data([knockout.psdValue, 0, 0, 0]))
        } else if layer.sourceTags?["knko"] == Data([0, 0, 0, 0]) {
          extra.text("8BIMknko"); extra.section(Data([0, 0, 0, 0]))
        }
      }
      if let mask = layer.vectorMask {
        extra.text("8BIM")
        extra.text("vmsk")
        var data = try PSDPaths.writeMask(mask, width: doc.width, height: doc.height)
        if depth != 8 && doc.colorMode == .rgb && layer.group?.passThrough == true {
          data.append(contentsOf: repeatElement(0, count: (4 - data.count % 4) % 4))
        }
        extra.section(data)
      }
      for (key, data) in shapeTags {
        extra.text(format.tagSignature(key) + key)
        let aligned = data.count.isMultiple(of: 2) ? data : data + Data([0])
        extra.section(aligned, lengthBytes: format.tagLengthBytes(key))
      }
      if let channels=layer.style?.restrictedChannels {
        extra.text("8BIM");extra.text("brst");extra.section(try PSDChannelBlending.write(channels))
      }
      if var style = layer.style {
        let original = layer.sourceTags?["lmfx"] ?? layer.sourceTags?["lfx2"]
        let linkedPatterns = style.effects.indices.filter {
          style.effects[$0].kind == .patternOverlay && style.effects[$0].pattern?.linked == true
        }
        let anchoredPattern = style.referenceOffset != nil && style.effects.contains { $0.kind == .patternOverlay }
        if !linkedPatterns.isEmpty || anchoredPattern {
          let point = style.patternReference(in: layer)
          if let stored = layer.sourceTags?["fxrp"] {
            // This record is also used by legacy shape fills. Rebase the style's
            // phase onto the retained point instead of shifting the shape fill.
            let savedPoint = try PSDPatternFill.referencePoint(stored)
            for index in linkedPatterns {
              guard var pattern = style.effects[index].pattern else { continue }
              pattern.placement = try pattern.flattenedPlacement()
              pattern.geometry = nil
              pattern.placement.phaseX += Float(point.x - savedPoint.x)
              pattern.placement.phaseY += Float(point.y - savedPoint.y)
              style.effects[index].pattern = pattern
            }
          } else {
            extra.text("8BIMfxrp")
            extra.section(try PSDPatternFill.referenceRecord(point))
          }
        }
        let data = try PSDLayerStyles.write(style, sharedLight: exportedLight, original: original,
                                            patterns: doc.patterns ?? [])
        if let legacy = layer.sourceTags?["lrFX"],
          let projection = try? PSDLayerStyles.legacyProjection(legacy, for: style, sharedLight: exportedLight) {
          extra.text("8BIMlrFX")
          extra.section(projection)
          if projection.count % 2 != 0 { extra.n(0, 1) }
        }
        let aligned = data.count.isMultiple(of: 2) ? data : data + Data([0])
        extra.text("8BIM"); extra.text("lfx2"); extra.section(aligned)
        extra.text("8BIM"); extra.text("iOpa"); extra.section(Data([UInt8((style.fillOpacity * 255).rounded()), 0, 0, 0]))
      }
      if case .gradientFill(let fill) = layer.content {
        let data = try PSDGradientFill.write(fill, original: layer.sourceTags?["GdFl"])
        extra.text("8BIM")
        extra.text("GdFl")
        extra.section(data)
        if data.count % 2 != 0 { extra.n(0, 1) }
      }
      if case .patternFill(let fill) = layer.content, let pattern = doc.pattern(fill.patternID) {
        let placement = try PSDPatternFill.exportPlacement(
          layer, width: doc.width, height: doc.height)
        let data = try PSDPatternFill.write(
          placement, pattern: pattern, original: layer.sourceTags?["PtFl"])
        extra.text("8BIM")
        extra.text("PtFl")
        extra.section(data)
        if data.count % 2 != 0 { extra.n(0, 1) }
      }
      if case .fill(let color) = layer.content {
        let fill = try PSDSolidColor.write(
          depth == 32 ? SRGBTransfer.linear(color) : color,
          original: layer.sourceTags?["SoCo"])
        extra.text("8BIM")
        extra.text("SoCo")
        extra.section(fill)
        if fill.count % 2 != 0 { extra.n(0, 1) }
      }
      if case .adjustment(.levels(let levels)) = layer.content {
        extra.text("8BIM")
        extra.text("levl")
        extra.section(try PSDLevels.write(levels, original: layer.sourceTags?["levl"]))
      }
      if case .adjustment(.curves(let curves)) = layer.content {
        let data = try PSDCurves.write(curves, original: layer.sourceTags?["curv"])
        extra.text("8BIM")
        extra.text("curv")
        extra.section(data)
        if data.count % 2 != 0 { extra.n(0, 1) }
      }
      if case .adjustment(.hueSaturation(let settings)) = layer.content {
        extra.text("8BIM")
        extra.text("hue2")
        extra.section(
          try PSDHueSaturation.write(
            settings, original: layer.sourceTags?["hue2"], includeRangeColors: true))
      }
      if case .adjustment(.gradientMap(let settings)) = layer.content {
        extra.text("8BIMgrdm")
        extra.section(try PSDGradientMap.write(settings, original: layer.sourceTags?["grdm"]))
      }
      if case .adjustment(.invert) = layer.content {
        extra.text("8BIMnvrt")
        extra.section(Data())
      }
      if case .adjustment(.tonalSteps(let settings)) = layer.content {
        let key = PSDTonalSteps.key(settings.kind)
        extra.text("8BIM")
        extra.text(key)
        extra.section(try PSDTonalSteps.write(settings, original: layer.sourceTags?[key]))
      }
      if case .adjustment(.colorLookup(let settings)) = layer.content {
        let data = try PSDColorLookup.write(settings, original: layer.sourceTags?["clrL"])
        extra.text("8BIMclrL"); extra.section(data)
        if data.count % 2 != 0 { extra.n(0, 1) }
      }
      if case .adjustment(.classic(let settings)) = layer.content {
        let key = PSDClassicAdjustment.key(settings.kind)
        let data = try PSDClassicAdjustment.write(settings, original: layer.sourceTags?[key])
        extra.text("8BIM"); extra.text(key); extra.section(data)
        if data.count % 2 != 0 { extra.n(0, 1) }
      }
      if case .adjustment(.colorBalance(let settings)) = layer.content {
        let data = try PSDColorBalance.write(settings, original: layer.sourceTags?["blnc"])
        extra.text("8BIM")
        extra.text("blnc")
        extra.section(data)
        if data.count % 2 != 0 { extra.n(0, 1) }
      }
      for (tag, content) in (layer.sourceTags ?? [:]).sorted(by: { $0.key < $1.key })
      where ![
        Layer.emptyRasterRecordTag, Layer.appliedMaskPaintFrameTag, "PhLG", "PhLF", "PhFE", "artb", "artd", "abdd", "luni", "lspf", "lyid", "lsct", "lsdk", "clbl", "vmsk", "vsms", "SoCo", "levl", "curv",
        "hue2", "blnc", "clrL", "vibA", "blwh", "phfl", "mixr", "selc", "expA", "thrs", "post", "nvrt", "grdm", "PtFl", "GdFl", "lfx2", "lmfx", "lrFX", "iOpa", "knko",
      ]
      .contains(tag) && !shapeTags.contains(where: { $0.0 == tag }) {
        // RGB channel exclusions come from the editable style, even after clearing them.
        if tag == "brst", doc.colorMode == .rgb { continue }
        if tag == "vogk", layer.vectorMask == nil, layer.shape == nil,
          PSDLiveShape.hasInvalidatedMaskOrigin(content) { continue }
        extra.text(format.tagSignature(tag))
        extra.text(tag)
        extra.section(content, lengthBytes: format.tagLengthBytes(tag))
        if content.count % 2 != 0 { extra.n(0, 1) }
      }
      if let id = compOutput.layerIDs[layer.id] {
        var identifier = PSDWriter(); identifier.n(Int(id), 4)
        extra.text("8BIMlyid"); extra.section(identifier.data)
      } else if let identifier = layer.sourceTags?["lyid"], identifier.count == 4 {
        extra.text("8BIMlyid"); extra.section(identifier)
      }
      var lock = PSDWriter()
      lock.data.append(try PSDLayerProtection.encode(layer.protection))
      extra.text("8BIM")
      extra.text("lspf")
      extra.section(lock.data)
      try records.section(extra.data)
    }
    // Write each channel directly, then patch its declared size in the earlier record.
    for (entryIndex, entry) in entries.enumerated() {
      try Task.checkCancellation()
      let layer = entry.0
      let surface: Surface?
      if case .raster(let pixels) = layer.content {
        surface = layer.usesEmptyRasterRecord ? nil : pixels
      } else if layer.isCanvasFill || layer.shape != nil {
        surface = try Renderer.layerSurface(layer, in: doc)
      } else {
        surface = nil
      }
      let storedLayerRows = layer.nativeMode == nil ? surface.flatMap {
        PSDStoredRows($0, kind: .layer,
          minimumPixels: $0.tileCount == 0 ? SmartObjectIO.maximumCanvasPixels : Surface.maximumDensePixels)
      } : nil
      let maskChannels = maskPlans[entryIndex].channels
      let firstMaskChannel = colorChannels + (layer.isBackground ? 0 : 1)
      let nativeSupports: [PSDNativeRowSupport?]
      if let native = layer.nativeMode, native.requiresPagedArchive {
        nativeSupports = try (0...native.mode.componentCount).map { component in
          try PSDNativeRowSupport(width: native.width, height: native.height,
            streams: [native.storedComponentRanges(component)])
        }
      } else { nativeSupports = [] }
      for channel in 0..<channelLengthOffsets[entryIndex].count {
        let start = output.count
        let isMask = channel >= firstMaskChannel
        let source = isMask ? maskChannels[channel - firstMaskChannel].samples : surface
        if let source {
          let storedRows = isMask ? PSDStoredRows(source, kind: .mask) : storedLayerRows
          let nativeSupport = !isMask && nativeSupports.indices.contains(channel) ? nativeSupports[channel] : nil
          let repeatedRows: ((Int) -> Int)?
          if let storedRows { repeatedRows = { storedRows.repeatedRows(from: $0) } }
          else if let nativeSupport { repeatedRows = { nativeSupport.repeatedRows(from: $0) } }
          else { repeatedRows = nil }
          try PSDChannelWriter.write(
            width: source.width, height: source.height, depth: depth,
            compression: compression, format: format, to: output,
            repeatedRows: repeatedRows
          ) { y in
            if let storedRows { return try storedRows.row(y, channel: channel, depth: depth) }
            if let nativeSupport, let native = layer.nativeMode {
              return try nativeSupport.row(y, depth: depth) { index in
                PSDModeStorage.sample(native.value(component: channel, index: index), mode: native.mode, component: channel)
              }
            }
            var row: [UInt8] = []
            row.reserveCapacity(source.width * (depth / 8))
            for x in 0..<source.width {
              let value: Float
              if !isMask, let native = layer.nativeMode {
                value = PSDModeStorage.sample(native.value(component: channel, index: y * source.width + x), mode: native.mode, component: channel)
              } else {
                let p = !isMask && depth == 32 ? source.linearPixel(x: x, y: y) : source.pixel(x: x, y: y)
                value = isMask ? unit(p.r) : [p.r, p.g, p.b, p.a][channel]
              }
              try PSDChannelCodec.append(value, depth: depth, to: &row)
            }
            return row
          }
        } else {
          try output.n(0, 2)
        }
        try output.patchLength(
          output.count - start, at: channelLengthOffsets[entryIndex][channel],
          width: format.sectionLengthBytes)
      }
    }
    while (output.count - recordsStart) % 4 != 0 { try output.n(0, 1) }
    try output.finishLength(recordsLength, width: format.sectionLengthBytes)
    if depth == 8 { try output.n(0, 4) }
    let layerMask = output
    let savedNames = (doc.paths ?? []).filter { !$0.isWorkPath }.map(\.name)
    for (key, data) in try PSDPatterns.exportBlocks(doc) {
      try layerMask.text(format.tagSignature(key))
      try layerMask.text(key)
      try layerMask.section(data, lengthBytes: format.tagLengthBytes(key))
      for _ in 0..<((4 - data.count % 4) % 4) { try layerMask.n(0, 1) }
    }
    if !savedNames.isEmpty {
      let names = PSDPaths.writeNames(savedNames)
      try layerMask.text(format.tagSignature("pths"))
      try layerMask.text("pths")
      try layerMask.section(names, lengthBytes: format.tagLengthBytes("pths"))
      for _ in 0..<((4 - names.count % 4) % 4) { try layerMask.n(0, 1) }
    }
    // Annotations do not participate in raster rendering. Retain their original
    // bytes, including unknown annotation kinds, until native note editing exists.
    if let annotations = doc.sourceMetadata?["psdGlobal_Anno"] {
      try layerMask.text(format.tagSignature("Anno") + "Anno")
      try layerMask.section(annotations, lengthBytes: format.tagLengthBytes("Anno"))
      for _ in 0..<((4 - annotations.count % 4) % 4) { try layerMask.n(0, 1) }
    }
    if let metadata=unmanagedColorMetadata {
      try layerMask.text(format.tagSignature("OCIO") + "OCIO")
      try layerMask.section(metadata,lengthBytes:format.tagLengthBytes("OCIO"))
      for _ in 0..<((4-metadata.count%4)%4){try layerMask.n(0,1)}
    }
    if let overlay = doc.sourceMetadata?["psdGlobal_LMsk"] {
      guard (13...16).contains(overlay.count), overlay[12] == 128 else {
        throw CraftError.unsupported("Unrecognized PSD user-mask display metadata.")
      }
      try layerMask.text(format.tagSignature("LMsk"))
      try layerMask.text("LMsk")
      try layerMask.section(overlay, lengthBytes: format.tagLengthBytes("LMsk"))
      for _ in 0..<((4 - overlay.count % 4) % 4) { try layerMask.n(0, 1) }
    }
    if let extensionSettings = doc.sourceMetadata?["psdGlobal_extn"] {
      try validateGeneratorExtension(extensionSettings)
      try layerMask.text(format.tagSignature("extn") + "extn")
      try layerMask.section(extensionSettings, lengthBytes: format.tagLengthBytes("extn"))
      for _ in 0..<((4 - extensionSettings.count % 4) % 4) { try layerMask.n(0, 1) }
    }
    if let linked = linkedSources {
      try layerMask.text(format.tagSignature("lnk2") + "lnk2")
      let width = format.tagLengthBytes("lnk2"), mark = try layerMask.reserveLength(width)
      for chunk in linked { try layerMask.append(chunk) }
      let length = layerMask.count - mark - width
      try layerMask.finishLength(mark, width: width)
      for _ in 0..<((4 - length % 4) % 4) { try layerMask.n(0, 1) }
    }
    if doc.layers.contains(where: { $0.smartFilters != nil }) {
      try layerMask.text(format.tagSignature("FEid") + "FEid")
      let width=format.tagLengthBytes("FEid"),mark=try layerMask.reserveLength(width),start=layerMask.count
      try PSDSmartFilters.writeCache(doc,to:layerMask)
      let length=layerMask.count-start;try layerMask.finishLength(mark,width:width)
      for _ in 0..<((4 - length % 4) % 4) {try layerMask.n(0,1)}
    }
    if let (key,data) = artboardOutput.global {
      try layerMask.text(format.tagSignature(key)+key)
      try layerMask.section(data,lengthBytes:format.tagLengthBytes(key))
      for _ in 0..<((4-data.count%4)%4) { try layerMask.n(0,1) }
    }
    try output.finishLength(maskLength, width: format.sectionLengthBytes)
    guard includeComposite else { return nil }
    return MergedWritePlan(document: doc, compression: compositeCompression,
      maximizeCompatibility: maximizeCompatibility, transparency: mergedTransparency,
      whiteMatte: mergedTransparency || (preservesOpaqueRGB32 && importedOpaqueMatte == 1),
      depth: depth, colorChannels: colorChannels, auxiliaryChannels: auxiliaryChannels,
      gray32: gray32Composite, grayInteger: grayIntegerComposite, opaqueProcess: opaqueProcess)
  }

  @inline(never)
  private static func writeMergedImage(_ plan: MergedWritePlan, format: PSDFileFormat, to output: PSDOutput) throws {
    let doc = plan.document
    let compositeCompression = plan.compression
    let maximizeCompatibility = plan.maximizeCompatibility
    let mergedTransparency = plan.transparency
    let whiteMatte = plan.whiteMatte
    let depth = plan.depth
    let colorChannels = plan.colorChannels
    let auxiliaryChannels = plan.auxiliaryChannels
    let gray32Composite = plan.gray32
    let grayIntegerComposite = plan.grayInteger
    let storedAuxiliary = auxiliaryChannels.map(PSDAuxiliaryChannels.storedRows)
    func auxiliaryRow(_ index: Int, _ y: Int) throws -> [UInt8] {
      if let stored = storedAuxiliary[index] { return try stored.row(y, channel: 0, depth: depth) }
      return try PSDAuxiliaryChannels.row(auxiliaryChannels[index], y: y, depth: depth)
    }
    if !maximizeCompatibility {
      // Retain the observed white RGB/8 placeholder. Integer white and floating
      // zero both PackBits-encode as single-byte runs. No process preview is used.
      let widthBytes = doc.width * (depth / 8)
      let placeholder = [UInt8](repeating: depth == 32 ? 0 : 255, count: widthBytes)
      let largestPackedRow = widthBytes + (widthBytes + 127) / 128
      // A wide, textured float auxiliary row can exceed the PSD RLE field.
      let storage: PSDCompression = format == .psd && !auxiliaryChannels.isEmpty
        && largestPackedRow > Int(UInt16.max) ? .raw : .rle
      try PSDChannelWriter.write(width: doc.width, height: doc.height, depth: depth, compression: storage,
        channels: colorChannels + auxiliaryChannels.count, format: format, to: output, repeatedRows: { index in
          let channel = index / doc.height, y = index % doc.height
          if channel < colorChannels { return doc.height - y }
          return storedAuxiliary[channel - colorChannels]?.repeatedRows(from: y) ?? 1
        }) { index in
          let channel = index / doc.height
          return channel < colorChannels ? placeholder : try auxiliaryRow(channel - colorChannels, index % doc.height)
        }
      return
    }
    let imageChannels = colorChannels + (mergedTransparency ? 1 : 0)
    if compositeCompression == .raw {
      let compositeBytes = try PSDChannelCodec.streamByteCount(width: doc.width, height: doc.height,
        depth: depth, channels: imageChannels + auxiliaryChannels.count)
      try output.requireCapacity(compositeBytes + 2)
    }
    let pagedComposite = doc.colorMode == .rgb && (doc.width*doc.height > Surface.maximumDensePixels
      || Renderer.groupCompositionExceedsBudget(doc,region:.init(x:0,y:0,width:doc.width,height:doc.height)))
      ? PSDCompositeRows(doc,transparency:whiteMatte):nil
    let sparseComposite = try pagedComposite?.sparseRows()
    let opaqueProcess = plan.opaqueProcess
    let opaqueProcessRows: PSDNativeRowSupport?
    if let opaqueProcess, opaqueProcess.requiresPagedArchive {
      opaqueProcessRows = try PSDNativeRowSupport(width: doc.width, height: doc.height,
        streams: (0..<colorChannels).map(opaqueProcess.storedComponentRanges))
    } else { opaqueProcessRows = nil }
    let pagedModeComposite = try gray32Composite == nil && grayIntegerComposite == nil
      && opaqueProcess == nil && doc.modeDescriptor != nil
      && (doc.width > NativeModeRaster.maximumPixels / doc.height || doc.layers.contains(where: { $0.nativeMode?.requiresPagedArchive == true }))
      ? PSDModeCompositeRows(doc) : nil
    let composite = try gray32Composite == nil && grayIntegerComposite == nil
      && pagedComposite == nil && pagedModeComposite == nil && opaqueProcess == nil
      ? Renderer.composite(doc) : nil
    let nativeComposite: NativeModeRaster?
    if let opaqueProcess {
      nativeComposite = opaqueProcess
    } else if let composite, let descriptor = doc.modeDescriptor {
      nativeComposite = try NativeModeRaster.converting(composite, to: descriptor.mode,
        depth: doc.depth, profile: descriptor.profile, intent: descriptor.intent)
    } else {
      nativeComposite = nil
    }
    let repeatedRows: ((Int) -> Int)?
    if sparseComposite != nil || grayIntegerComposite?.usesSparseRows == true
      || gray32Composite?.usesSparseRows == true || opaqueProcessRows != nil
      || storedAuxiliary.contains(where: { $0 != nil }) {
      repeatedRows = { index in
        let channel = index / doc.height, y = index % doc.height
        if channel >= imageChannels {
          return storedAuxiliary[channel - imageChannels]?.repeatedRows(from: y) ?? 1
        }
        return grayIntegerComposite?.repeatedRows(from: y) ?? gray32Composite?.repeatedRows(from: y) ?? sparseComposite?.repeatedRows(from: y)
          ?? opaqueProcessRows?.repeatedRows(from: y) ?? 1
      }
    } else { repeatedRows = nil }
    try PSDChannelWriter.write(width: doc.width, height: doc.height, depth: depth,
      compression: compositeCompression, channels: imageChannels + auxiliaryChannels.count,
      format: format, to: output, repeatedRows: repeatedRows) { index in
        let channel = index / doc.height, y = index % doc.height
        try Task.checkCancellation()
        if channel >= imageChannels { return try auxiliaryRow(channel - imageChannels, y) }
        if let grayIntegerComposite { return try grayIntegerComposite.photoshopRow(y, channel: channel, transparency: mergedTransparency) }
        if let gray32Composite { return try gray32Composite.row(y, channel: channel, transparency: mergedTransparency) }
        if let sparseComposite { return try sparseComposite.row(y, channel: channel, depth: depth) }
        if let pagedComposite {return try pagedComposite.row(y,channel:channel,depth:depth)}
        if let pagedModeComposite {return try pagedModeComposite.row(y,channel:channel,depth:depth)}
        if let opaqueProcess, let opaqueProcessRows {
          return try opaqueProcessRows.row(y, depth: depth) { position in
            PSDModeStorage.mergedSample(opaqueProcess, component: channel, index: position)
          }
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(doc.width * (depth / 8))
        for x in 0..<doc.width {
          let value: Float
          if let nativeComposite {
            value = PSDModeStorage.mergedSample(nativeComposite, component: channel, index: y * doc.width + x)
          } else {
            let p = depth == 32
              ? PSDMergedSample.encodeLinear(composite!.linearPixel(x: x, y: y),transparency:whiteMatte)
              : PSDMergedSample.encode(composite!.pixel(x: x, y: y), depth: depth)
            value = [p.r, p.g, p.b, p.a][channel]
          }
          try PSDChannelCodec.append(
            value, depth: depth,
            to: &bytes)
        }
        return bytes
    }
  }

  package static func supportsLiveShape(_ layer: Layer, in document: CraftDocument) -> Bool {
    PSDLiveShape.supported(layer, in: document)
  }
}
