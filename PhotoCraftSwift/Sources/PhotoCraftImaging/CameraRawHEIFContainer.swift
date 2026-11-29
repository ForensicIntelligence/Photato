import Foundation

/// Resolves the primary HEIF image and its ordered coded tiles from the container's item tables.
struct HEIFPrimaryImage {
  struct InvalidContainer: Error, CustomStringConvertible {
    var description: String
    init(_ detail: String) { description = detail }
  }

  struct Reader {
    let source: Data
    var offset: Int
    let end: Int

    init(_ source: Data, _ range: Range<Int>) {
      self.source = source
      offset = range.lowerBound
      end = range.upperBound
    }

    mutating func bytes(_ count: Int) throws -> Range<Int> {
      guard count >= 0, count <= end - offset else { throw InvalidContainer("Truncated HEIF box.") }
      let start = offset
      offset += count
      return start..<offset
    }

    mutating func number(_ count: Int) throws -> Int {
      guard (0...8).contains(count) else { throw InvalidContainer("Unsupported HEIF integer size.") }
      let range = try bytes(count)
      let value = source[range].reduce(UInt64.zero) { ($0 << 8) | UInt64($1) }
      guard let result = Int(exactly: value) else { throw InvalidContainer("HEIF integer exceeds host range.") }
      return result
    }

    mutating func code() throws -> String {
      let range = try bytes(4)
      return String(decoding: source[range], as: UTF8.self)
    }

    mutating func boxes() throws -> [Box] {
      var contents: [Box] = []
      while offset < end {
        guard contents.count < 16_384 else { throw InvalidContainer("Too many HEIF metadata boxes.") }
        let start = offset
        let size = try number(4)
        let type = try code()
        let length: Int
        switch size {
        case 0: length = end - start
        case 1: length = try number(8)
        default: length = size
        }
        let remaining = end - start
        let header = offset - start
        guard (header...remaining).contains(length) else { throw InvalidContainer("Invalid HEIF box length.") }
        contents.append(Box(type: type, payload: try bytes(length - header)))
      }
      return contents
    }
  }

  struct Box {
    let type: String
    let payload: Range<Int>
  }

  struct Tile {
    let width: Int
    let height: Int
    let configuration: Data
    let sample: Data
  }

  let width: Int
  let height: Int
  let columns: Int
  let rows: Int
  let matrix: Int
  let tiles: [Tile]

  init(_ file: Data) throws {
    var input = Reader(file, file.startIndex..<file.endIndex)
    let topLevel = try input.boxes()
    guard let meta = topLevel.first(where: { $0.type == "meta" }) else {
      throw InvalidContainer("HEIF image metadata is missing.")
    }
    var reader = Reader(file, meta.payload)
    guard try reader.number(4) == 0 else { throw InvalidContainer("Unsupported HEIF metadata version.") }
    let metadata = try reader.boxes()
    guard let primary = metadata.first(where: { $0.type == "pitm" }),
      let descriptions = metadata.first(where: { $0.type == "iinf" }),
      let locations = metadata.first(where: { $0.type == "iloc" }),
      let properties = metadata.first(where: { $0.type == "iprp" }) else {
      throw InvalidContainer("Incomplete HEIF primary image metadata.")
    }
    var item = Reader(file, primary.payload)
    let version = try item.number(4) >> 24
    guard version <= 1 else { throw InvalidContainer("Unsupported HEIF primary item version.") }
    let id = try item.number(version == 0 ? 2 : 4)
    let type = try Self.type(of: id, in: descriptions, source: file)
    guard let type, ["hvc1", "hev1", "grid"].contains(type) else {
      throw InvalidContainer("Unsupported HEIF primary image type.")
    }

    var container = Reader(file, properties.payload)
    let propertyBoxes = try container.boxes()
    guard let propertyList = propertyBoxes.first(where: { $0.type == "ipco" }) else {
      throw InvalidContainer("HEIF image properties are missing.")
    }
    var propertyReader = Reader(file, propertyList.payload)
    let available = try propertyReader.boxes()
    let maps = propertyBoxes.filter { $0.type == "ipma" }
    func attributes(of item: Int) throws -> [Box] {
      let attributes = try maps.flatMap { try Self.associations(of: item, in: $0, available: available, source: file) }
      for transform in attributes {
        if ["imir","clap"].contains(transform.type) || (transform.type == "irot"
          && file[transform.payload].first != 0) {
          throw InvalidContainer("The HEIF spatial transform requires the system image importer.")
        }
      }
      return attributes
    }

    let primaryProperties = try attributes(of: id)
    let dimensions = try Self.extent(in: primaryProperties, source: file)
    width = dimensions.width
    height = dimensions.height
    matrix = try Self.matrix(in: primaryProperties, source: file)
    let idat = metadata.first(where: { $0.type == "idat" })?.payload

    let tileIDs: [Int]
    if type == "grid" {
      let grid = try Self.load(id, from: locations, idat: idat, source: file)
      var definition = Reader(grid, 0..<grid.count)
      guard try definition.number(1) == 0 else { throw InvalidContainer("Unsupported HEIF grid version.") }
      let flags = try definition.number(1)
      guard flags <= 1 else { throw InvalidContainer("Unsupported HEIF grid flags.") }
      rows = try definition.number(1) + 1
      columns = try definition.number(1) + 1
      guard columns <= 32, rows <= 32,
        try definition.number(flags == 0 ? 2 : 4) == width,
        try definition.number(flags == 0 ? 2 : 4) == height,
        let references = metadata.first(where: { $0.type == "iref" }) else {
        throw InvalidContainer("Invalid HEIF grid dimensions or references.")
      }
      tileIDs = try Self.gridTiles(of: id, in: references, source: file)
      guard tileIDs.count == rows * columns else { throw InvalidContainer("Incomplete HEIF image grid.") }
    } else {
      columns = 1
      rows = 1
      tileIDs = [id]
    }

    var assembled: [Tile] = []
    var encodedBytes = 0
    for item in tileIDs {
      let kind = try Self.type(of: item, in: descriptions, source: file)
      guard kind == "hvc1" || kind == "hev1" else { throw InvalidContainer("Unsupported HEIF grid tile type.") }
      let tileProperties = try attributes(of: item)
      if item != id, tileProperties.contains(where: { $0.type == "colr" }),
        try Self.matrix(in: tileProperties, source: file) != matrix {
        throw InvalidContainer("HEIF grid tiles require a common color matrix.")
      }
      let dimensions = try Self.extent(in: tileProperties, source: file)
      guard let setup = tileProperties.first(where: { $0.type == "hvcC" }),
        (23...65_536).contains(setup.payload.count) else {
        throw InvalidContainer("Invalid HEIF decoder configuration.")
      }
      let configuration = file.subdata(in: setup.payload)
      guard configuration[0] == 1, configuration[16] & 3 == 1,
        configuration[17] & 7 == 0, configuration[18] & 7 == 0 else {
        throw InvalidContainer("This HEIF image requires the system sample conversion.")
      }
      let sample = try Self.load(item, from: locations, idat: idat, source: file)
      guard sample.count <= 96*1024*1024 - encodedBytes else {
        throw InvalidContainer("HEIF image data exceeds the decoder budget.")
      }
      encodedBytes += sample.count
      assembled.append(.init(width: dimensions.width, height: dimensions.height, configuration: configuration, sample: sample))
    }
    guard let first = assembled.first,
      ((rows == 1 && columns == 1) || (first.width.isMultiple(of: 2) && first.height.isMultiple(of: 2))),
      assembled.allSatisfy({ $0.width == first.width && $0.height == first.height }),
      (first.width*(columns-1)+1...first.width*columns).contains(width),
      (first.height*(rows-1)+1...first.height*rows).contains(height) else {
      throw InvalidContainer("HEIF grid tiles do not cover the primary extent.")
    }
    tiles = assembled
  }

  static func extent(in properties: [Box], source: Data) throws -> (width: Int, height: Int) {
    guard let extent = properties.first(where: { $0.type == "ispe" }) else {
      throw InvalidContainer("HEIF image dimensions are missing.")
    }
    var reader = Reader(source, extent.payload)
    guard try reader.number(4) == 0 else { throw InvalidContainer("Unsupported HEIF extent version.") }
    let width = try reader.number(4), height = try reader.number(4)
    guard (1...32_768).contains(width), (1...32_768).contains(height),
      width <= 100_000_000 / height else { throw InvalidContainer("HEIF image exceeds the planar decoder budget.") }
    return (width, height)
  }

  static func matrix(in properties: [Box], source: Data) throws -> Int {
    for box in properties where box.type == "colr" {
      var reader = Reader(source, box.payload)
      guard try reader.code() == "nclx" else { continue }
      let primaries = try reader.number(2)
      let transfer = try reader.number(2)
      let code = try reader.number(2)
      let fullRange = try reader.number(1) & 0x80 != 0
      guard [1,2,6,12].contains(primaries), [1,2,6,13].contains(transfer),
        [1,5,6].contains(code), fullRange else {
        throw InvalidContainer("This HEIF color description requires the system image importer.")
      }
      return code
    }
    throw InvalidContainer("The HEIF image has no explicit full-range color matrix.")
  }

  static func gridTiles(of id: Int, in box: Box, source: Data) throws -> [Int] {
    var reader = Reader(source, box.payload)
    let version = try reader.number(4) >> 24
    guard version <= 1 else { throw InvalidContainer("Unsupported HEIF item reference version.") }
    let references = try reader.boxes()
    let idSize = version == 0 ? 2 : 4
    for reference in references where reference.type == "dimg" {
      var item = Reader(source, reference.payload)
      guard try item.number(idSize) == id else { continue }
      let count = try item.number(2)
      guard count <= 1024, item.end-item.offset == count*idSize else {
        throw InvalidContainer("Invalid HEIF tile reference count.")
      }
      return try (0..<count).map { _ in try item.number(idSize) }
    }
    throw InvalidContainer("Missing HEIF grid tile references.")
  }

  static func type(of id: Int, in box: Box, source: Data) throws -> String? {
    var info = Reader(source, box.payload)
    let version = try info.number(4) >> 24
    guard version <= 1 else { throw InvalidContainer("Unsupported HEIF item-info version.") }
    let count = try info.number(version == 0 ? 2 : 4)
    let descriptions = try info.boxes()
    guard count == descriptions.count else { throw InvalidContainer("Incomplete HEIF item descriptions.") }
    for description in descriptions where description.type == "infe" {
      var reader = Reader(source, description.payload)
      let version = try reader.number(4) >> 24
      guard version == 2 || version == 3 else { continue }
      let candidate = try reader.number(version == 2 ? 2 : 4)
      let protection = try reader.number(2)
      if candidate == id {
        guard protection == 0 else { throw InvalidContainer("Protected HEIF image cannot be decoded.") }
        return try reader.code()
      }
    }
    return nil
  }

  static func associations(of id: Int, in box: Box, available: [Box], source: Data) throws -> [Box] {
    var reader = Reader(source, box.payload)
    let flags = try reader.number(4)
    let version = flags >> 24
    guard version <= 1 else { throw InvalidContainer("Unsupported HEIF association version.") }
    let largeIndices = flags & 1 != 0
    let entryCount = try reader.number(4)
    guard entryCount <= 4_096 else { throw InvalidContainer("Too many HEIF property associations.") }
    var result: [Box] = []
    for _ in 0..<entryCount {
      let item = try reader.number(version == 0 ? 2 : 4)
      let count = try reader.number(1)
      for _ in 0..<count {
        let reference = try reader.number(largeIndices ? 2 : 1)
        let index = reference & (largeIndices ? 0x7fff : 0x7f)
        if item == id, index > 0 {
          guard index <= available.count else { throw InvalidContainer("Unknown HEIF image property.") }
          result.append(available[index - 1])
        }
      }
    }
    return result
  }

  static func load(_ id: Int, from box: Box, idat: Range<Int>?, source: Data) throws -> Data {
    var reader = Reader(source, box.payload)
    let version = try reader.number(4) >> 24
    guard version <= 2 else { throw InvalidContainer("Unsupported HEIF location version.") }
    let sizes = try reader.number(2)
    let offsetSize = (sizes >> 12) & 15, lengthSize = (sizes >> 8) & 15
    let baseSize = (sizes >> 4) & 15, indexSize = version == 0 ? 0 : sizes & 15
    let count = try reader.number(version < 2 ? 2 : 4)
    guard count <= 4_096 else { throw InvalidContainer("Too many HEIF item locations.") }
    for _ in 0..<count {
      let item = try reader.number(version < 2 ? 2 : 4)
      let method = version == 0 ? 0 : try reader.number(2) & 15
      let reference = try reader.number(2)
      let base = try reader.number(baseSize)
      let extents = try reader.number(2)
      var data = Data()
      if item == id {
        guard reference == 0, method <= 1, method == 0 || idat != nil else {
          throw InvalidContainer("Unsupported HEIF primary image storage.")
        }
      }
      for _ in 0..<extents {
        _ = try reader.number(indexSize)
        let offset = try reader.number(offsetSize)
        let length = try reader.number(lengthSize)
        guard item == id else { continue }
        let range = method == 1 ? idat : source.startIndex..<source.endIndex
        guard let range, base <= range.count, offset <= range.count-base,
          length > 0, length <= range.count-base-offset, data.count <= 96*1024*1024-length else {
          throw InvalidContainer("HEIF image data extent is outside its bounds.")
        }
        let start = range.lowerBound + base + offset
        data.append(source[start..<start+length])
      }
      if item == id, !data.isEmpty { return data }
    }
    throw InvalidContainer("No coded data for the HEIF primary image.")
  }
}
