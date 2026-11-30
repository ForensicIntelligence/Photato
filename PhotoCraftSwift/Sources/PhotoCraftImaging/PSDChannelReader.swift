import Foundation
import PhotoCraftCore
import zlib

/// One decoded scanline at a time. Source sections view memory or a file-backed
/// input; ZIP keeps only a 64 KiB input window, zlib state and the requested row.
/// The document/tile/file budgets still apply independently of this scratch space.
final class PSDChannelReader {
  private var source: PSDReader
  private var lengths: PSDReader?
  private let rowLengthBytes: Int
  private let rowBytes: Int
  private let width: Int
  private let depth: Int
  private let compression: Int
  private let finishesZIP: Bool
  private var zip: PSDZIPReader?
  private(set) var remainingRows: Int
  var hasSeekableRows: Bool { compression == 0 || compression == 1 }

  init(
    _ source: PSDReader, width: Int, height: Int, depth: Int, channels: Int = 1,
    format: PSDFileFormat = .psd
  ) throws {
    let expected = try PSDChannelCodec.streamByteCount(
      width: width, height: height, depth: depth, channels: channels)
    self.source = source
    self.width = width
    self.depth = depth
    rowBytes = width * (depth / 8)
    remainingRows = height * channels
    rowLengthBytes = format.rowLengthBytes
    compression = try self.source.u16()
    finishesZIP = true
    switch compression {
    case 0: break
    case 1:
      lengths = try self.source.view(remainingRows * rowLengthBytes)
    case 2, 3:
      zip = try PSDZIPReader(self.source, expected: expected, largeStream: true)
    default:
      throw CraftError.unsupported("Unknown PSD channel compression \(compression).")
    }
  }

  private init(plane: PSDReader, lengths: PSDReader?, parent: PSDChannelReader, height: Int,
    zipCheckpoint: PSDZIPReader? = nil) {
    source = plane
    self.lengths = lengths
    rowLengthBytes = parent.rowLengthBytes
    rowBytes = parent.rowBytes
    width = parent.width
    depth = parent.depth
    compression = parent.compression
    zip = zipCheckpoint
    finishesZIP = zipCheckpoint == nil
    remainingRows = height
  }

  /// Retain RGB witnesses around the mask crop and leave the main stream at
  /// alpha. A ZIP checkpoint holds one inflate window, not a decoded plane.
  func detachMergedRGBPlanes(height: Int, rows: Range<Int>) throws -> [PSDChannelReader] {
    guard height > 0, height <= remainingRows / 3, !rows.isEmpty,
      rows.lowerBound >= 0, rows.upperBound <= height
    else { throw CraftError.invalid("Invalid Photoshop merged color rows.") }
    if hasSeekableRows {
      let planes = try detachSeekablePlanes(count: 3, height: height)
      for plane in planes { try plane.discardRows(rows.lowerBound) }
      return planes
    }
    guard let zip else { throw CraftError.invalid("Missing Photoshop merged ZIP stream.") }
    var planes: [PSDChannelReader] = []
    for _ in 0..<3 {
      try discardRows(rows.lowerBound)
      planes.append(try PSDChannelReader(plane: source, lengths: nil, parent: self,
        height: rows.count, zipCheckpoint: zip.checkpoint()))
      try discardRows(height - rows.lowerBound)
    }
    return planes
  }

  /// Move past the merged process planes while retaining independent bounded
  /// readers. Later saved alpha or spot planes remain in this stream.
  func detachSeekablePlanes(count: Int, height: Int) throws -> [PSDChannelReader] {
    guard hasSeekableRows, (1...5).contains(count), (1...Surface.maxDimension).contains(height),
      height <= remainingRows / count else {
      throw CraftError.invalid("Invalid Photoshop merged plane geometry.")
    }
    var readers: [PSDChannelReader] = []
    readers.reserveCapacity(count)
    for _ in 0..<count {
      try Task.checkCancellation()
      let table = try lengths?.view(height * rowLengthBytes)
      let payloadBytes: Int
      if var entries = table {
        let data = try entries.bytes(entries.remaining)
        payloadBytes = try data.withUnsafeBytes { records in
          var total = 0
          for row in 0..<height {
            if row % 1024 == 0 { try Task.checkCancellation() }
            let offset = row * rowLengthBytes
            let length = rowLengthBytes == 2
              ? Int(UInt16(bigEndian: records.loadUnaligned(fromByteOffset: offset, as: UInt16.self)))
              : Int(UInt32(bigEndian: records.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            guard length <= source.remaining - total else {
              throw CraftError.invalid("Truncated Photoshop merged plane.")
            }
            total += length
          }
          return total
        }
      } else {
        payloadBytes = height * rowBytes
      }
      let plane = try source.view(payloadBytes)
      readers.append(PSDChannelReader(plane: plane, lengths: table, parent: self, height: height))
    }
    remainingRows -= height * count
    try finishIfAtEnd()
    return readers
  }

  func nextRow() throws -> [UInt8] {
    guard remainingRows > 0 else {
      throw CraftError.invalid("No remaining PSD channel rows.")
    }
    var row: [UInt8]
    switch compression {
    case 0:
      row = Array(try source.bytes(rowBytes))
    case 1:
      let length = try lengths!.length(rowLengthBytes)
      row = try PSDCodec.decodePackBits(source.view(length), expected: rowBytes)
    default:
      row = try zip!.read(rowBytes)
      if compression == 3 {
        PSDChannelCodec.predict(&row, width: width, depth: depth, decode: true)
      }
    }
    remainingRows -= 1
    try finishIfAtEnd()
    return row
  }

  /// Inspect a few seekable rows without advancing the live channel decoder.
  /// RLE layer rows have their own lengths, so only the selected rows are decoded.
  func inspectPlaneRows(at indices: [Int], height: Int, _ visit: ([UInt8]) throws -> Void) throws {
    guard hasSeekableRows, (1...Surface.maxDimension).contains(height), height <= remainingRows,
      let last = indices.last, indices[0] >= 0, last < height,
      Swift.zip(indices, indices.dropFirst()).allSatisfy({ $0.0 < $0.1 })
    else { throw CraftError.invalid("Invalid Photoshop plane row sample.") }
    var payload = source
    guard var lengths else {
      var nextRow = 0
      for index in indices {
        try Task.checkCancellation()
        _ = try payload.view((index - nextRow) * rowBytes)
        try visit(Array(payload.bytes(rowBytes)))
        nextRow = index + 1
      }
      return
    }
    let table = try lengths.bytes((last + 1) * rowLengthBytes)
    try table.withUnsafeBytes { entries in
      var wanted = 0, skipped = 0
      for row in 0...last {
        if row % 1024 == 0 { try Task.checkCancellation() }
        let offset = row * rowLengthBytes
        let length = rowLengthBytes == 2
          ? Int(UInt16(bigEndian: entries.loadUnaligned(fromByteOffset: offset, as: UInt16.self)))
          : Int(UInt32(bigEndian: entries.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
        guard length <= payload.remaining - skipped else {
          throw CraftError.invalid("Truncated Photoshop layer row.")
        }
        if row == indices[wanted] {
          _ = try payload.view(skipped)
          try visit(PSDCodec.decodePackBits(payload.view(length), expected: rowBytes))
          wanted += 1
          skipped = 0
        } else {
          skipped += length
        }
      }
    }
  }

  /// A uniform packet is reusable after its decoded bytes matched every sample
  /// of the caller's fixed implicit row. Retained packets belong to one plane.
  func nextSparseRow(uniformPacket: inout Data?, isUniform: ([UInt8]) -> Bool) throws -> [UInt8]? {
    try Task.checkCancellation()
    guard remainingRows > 0 else { throw CraftError.invalid("Expected another Photoshop row.") }
    if compression != 1 {
      let row = try nextRow()
      return isUniform(row) ? nil : row
    }
    let length = try lengths!.length(rowLengthBytes)
    let changed: [UInt8]?
    if length <= rowBytes * 2 {
      let packet = try source.bytes(length)
      if packet == uniformPacket {
        changed = nil
      } else {
        let row = try PSDCodec.decodePackBits(packet, expected: rowBytes)
        if isUniform(row) { uniformPacket = packet; changed = nil }
        else { changed = row }
      }
    } else {
      let row = try PSDCodec.decodePackBits(source.view(length), expected: rowBytes)
      changed = isUniform(row) ? nil : row
    }
    remainingRows -= 1
    try finishIfAtEnd()
    return changed
  }

  private func finishIfAtEnd() throws {
    guard remainingRows == 0 else { return }
    if let zip {
      if finishesZIP { try zip.finish() }
    } else if source.remaining != 0 {
      throw CraftError.invalid("Unexpected PSD channel bytes.")
    }
  }

  /// Validate even unused caches/channels, without allocating their full output.
  func discardRows(_ count: Int) throws {
    guard (0...remainingRows).contains(count) else {
      throw CraftError.invalid("Invalid number of PSD rows to discard.")
    }
    guard count > 0 else { return }
    if compression == 0 {
      // Unused raw rows need only a bounds check. Keep the file cursor at the
      // first retained plane without fetching every byte of the preview.
      try Task.checkCancellation()
      _ = try source.view(count * rowBytes)
      remainingRows -= count
      try finishIfAtEnd()
      return
    }
    guard compression == 1 else {
      for _ in 0..<count { _ = try nextRow() }
      return
    }
    var validated: Data?
    for _ in 0..<count {
      try Task.checkCancellation()
      let length = try lengths!.length(rowLengthBytes)
      if length <= rowBytes * 2 {
        let packed = try source.bytes(length)
        if packed != validated {
          _ = try PSDCodec.decodePackBits(packed, expected: rowBytes)
          validated = packed
        }
      } else {
        // Valid files can contain arbitrary trailing PackBits no-ops. Keep the
        // existing bounded streaming validator for unusually long rows.
        _ = try PSDCodec.decodePackBits(source.view(length), expected: rowBytes)
      }
      remainingRows -= 1
    }
    try finishIfAtEnd()
  }

  func discardRemaining() throws { try discardRows(remainingRows) }
}

/// Incremental zlib reader with exact input/output, checksum and end-marker
/// validation. No pointer into Data/Array escapes its withUnsafe* scope.
final class PSDZIPReader {
  static let inputChunkBytes = 64 * 1024
  private var source: PSDReader
  private var input = Data()
  private var inputOffset = 0
  private var stream = z_stream()
  private var initialized = false
  private var ended = false
  private var decoded = 0
  private let expected: Int

  init(_ source: PSDReader, expected: Int, largeStream: Bool = false) throws {
    guard expected > 0, expected <= (largeStream ? Surface.maxPixels*4*56:PSDChannelCodec.byteLimit),
      source.remaining > 0, source.remaining <= (largeStream ? PSDCodec.maximumFileBytes:PSDChannelCodec.byteLimit)
    else { throw CraftError.invalid("Invalid PSD ZIP size.") }
    self.source = source
    self.expected = expected
    guard inflateInit_(&stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
      throw CraftError.invalid("Cannot initialize PSD ZIP decoder.")
    }
    initialized = true
  }

  private init(copying original: PSDZIPReader) throws {
    source = original.source
    input = original.input
    inputOffset = original.inputOffset
    decoded = original.decoded
    expected = original.expected
    guard !original.ended, inflateCopy(&stream, &original.stream) == Z_OK else {
      throw CraftError.invalid("Cannot retain Photoshop merged ZIP rows.")
    }
    initialized = true
  }

  /// The main reader advances over every byte and validates the checksum and
  /// end marker. A checkpoint can replay a row range independently.
  func checkpoint() throws -> PSDZIPReader { try PSDZIPReader(copying: self) }

  deinit {
    if initialized { inflateEnd(&stream) }
  }

  func read(_ count: Int) throws -> [UInt8] {
    try Task.checkCancellation()
    guard count > 0, count <= Surface.maxDimension*4, count <= expected - decoded else {
      throw CraftError.invalid("PSD ZIP output exceeds its declared size.")
    }
    var output = [UInt8](repeating: 0, count: count)
    var offset = 0
    while offset < count && !ended { offset += try pump(into: &output, at: offset) }
    guard offset == count else {
      throw CraftError.invalid("Truncated PSD ZIP output.")
    }
    decoded += count
    return output
  }

  func finish() throws {
    guard decoded == expected else {
      throw CraftError.invalid("Incomplete PSD ZIP output.")
    }
    // zlib may still need to read the checksum after the final output byte.
    // A one-byte sentinel detects an oversized stream without expanding it.
    var sentinel: [UInt8] = [0]
    while !ended {
      guard try pump(into: &sentinel, at: 0) == 0 else {
        throw CraftError.invalid("Oversized PSD ZIP output.")
      }
    }
    guard source.remaining == 0, inputOffset == input.count else {
      throw CraftError.invalid("Unexpected bytes after PSD ZIP stream.")
    }
  }

  private func pump(into output: inout [UInt8], at offset: Int) throws -> Int {
    if inputOffset == input.count && source.remaining > 0 {
      input = try source.bytes(min(Self.inputChunkBytes, source.remaining))
      inputOffset = 0
    }
    let available = input.count - inputOffset
    let capacity = output.count - offset
    var consumed = 0
    var produced = 0
    let status = input.withUnsafeBytes { bytes in
      output.withUnsafeMutableBufferPointer { target in
        stream.next_in = UnsafeMutablePointer(
          mutating: bytes.bindMemory(to: UInt8.self).baseAddress?.advanced(by: inputOffset))
        stream.avail_in = uInt(available)
        stream.next_out = target.baseAddress!.advanced(by: offset)
        stream.avail_out = uInt(capacity)
        let result = zlib.inflate(&stream, Z_NO_FLUSH)
        consumed = available - Int(stream.avail_in)
        produced = capacity - Int(stream.avail_out)
        stream.next_in = nil
        stream.next_out = nil
        return result
      }
    }
    inputOffset += consumed
    guard status == Z_OK || status == Z_STREAM_END,
      consumed > 0 || produced > 0 || status == Z_STREAM_END
    else { throw CraftError.invalid("Corrupt or truncated PSD ZIP stream.") }
    ended = status == Z_STREAM_END
    return produced
  }
}
