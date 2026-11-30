import CryptoKit
import Darwin
import Foundation

public enum RasterScratchFailure: Error, LocalizedError, Equatable, Sendable {
  case capacity(requiredBytes: Int, limitBytes: Int)
  case io(operation: String, code: Int32)
  public var errorDescription: String? {
    switch self {
    case .capacity: "Raster scratch storage exceeds its admitted disk budget."
    case .io(let operation, let code): "Raster scratch \(operation) failed: \(String(cString: strerror(code)))"
    }
  }
}

/// Append-only anonymous scratch. Published samples are never modified. Immutable
/// mappings retain the descriptor independently of the writer and document lifetime.
/// macOS manages mapped-page residency; no whole-raster heap buffer is retained.
public final class RasterTileStore: @unchecked Sendable {
  public static let defaultMaximumBytes = 2_199_023_255_552
  private static let segmentBytes = 64 * 1024 * 1024
  private let file: ScratchDescriptor
  private let maximumBytes: Int
  private let lock = NSLock()
  private var segments: [RasterScratchSegment] = []
  private var count = 0
  private var componentBytes = 0
  public var storedBytes: Int { lock.lock(); defer { lock.unlock() }; return count }
  package func hasCapacity(for bytes: Int) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    return bytes >= 0 && bytes <= maximumBytes - count - componentBytes
  }
  /// One decode shares its disk allowance across RGBA tiles and raw components.
  func reserveComponentScratch(bytes: Int) throws {
    lock.lock(); defer { lock.unlock() }
    guard bytes >= 0 else { throw CraftError.invalid("Invalid component scratch reservation.") }
    guard bytes <= maximumBytes - count - componentBytes else {
      let required = (count + componentBytes).addingReportingOverflow(bytes)
      throw RasterScratchFailure.capacity(requiredBytes: required.overflow ? Int.max : required.partialValue, limitBytes: maximumBytes)
    }
    componentBytes += bytes
  }
  public func retainSource(byteCount: Int, read: (Int, Int) throws -> Data) throws -> FileBackedSource {
    try reserveComponentScratch(bytes: byteCount)
    return try FileBackedSource.retain(byteCount: byteCount, read: read)
  }
  public init(maximumBytes: Int = defaultMaximumBytes, directory: URL? = nil) throws {
    guard maximumBytes >= 0, maximumBytes <= Self.defaultMaximumBytes,
      MemoryLayout<Pixel>.size == 16, MemoryLayout<Pixel>.stride == 16 else {
      throw CraftError.invalid("Invalid raster scratch capacity or sample layout.")
    }
    self.maximumBytes = maximumBytes
    file = try ScratchDescriptor(directory: directory, prefix: "photato-raster", suffix: "tiles")
  }
  func append(_ tile: RasterTile) throws -> RasterTile {
    try Task.checkCancellation()
    guard tile.count == TileArchive.pixelCount, tile.allSatisfy(\.isFinite) else { throw CraftError.invalid("Invalid scratch tile samples.") }
    lock.lock(); defer { lock.unlock() }
    guard TileArchive.byteCount <= maximumBytes - count - componentBytes else {
      throw RasterScratchFailure.capacity(requiredBytes: count + componentBytes + TileArchive.byteCount, limitBytes: maximumBytes)
    }
    let index = count / Self.segmentBytes, offset = count % Self.segmentBytes
    if index == segments.count {
      let length = (index + 1) * Self.segmentBytes
      guard ftruncate(file.fd, off_t(length)) == 0 else { throw RasterScratchFailure.io(operation: "growth", code: errno) }
      let mapping = mmap(nil, Self.segmentBytes, PROT_READ, MAP_SHARED, file.fd, off_t(index * Self.segmentBytes))
      guard let mapping, mapping != MAP_FAILED else { throw RasterScratchFailure.io(operation: "mapping", code: errno) }
      _ = madvise(mapping, Self.segmentBytes, MADV_RANDOM)
      segments.append(RasterScratchSegment(file: file, address: mapping, length: Self.segmentBytes))
    }
    try tile.withUnsafeBufferPointer { samples in
      let bytes = UnsafeRawBufferPointer(samples)
      var done = 0
      while done < bytes.count {
        let written = pwrite(file.fd, bytes.baseAddress!.advanced(by: done), bytes.count - done, off_t(count + done))
        if written < 0 && errno == EINTR { continue }
        guard written > 0 else { throw RasterScratchFailure.io(operation: "write", code: written == 0 ? EIO : errno) }
        done += written
      }
    }
    let result = RasterTile(segment: segments[index], offset: offset)
    count += TileArchive.byteCount
    return result
  }
}

final class ScratchDescriptor: @unchecked Sendable {
  let fd: Int32

  init(directory: URL? = nil, prefix: String, suffix: String) throws {
    let folder = directory ?? FileManager.default.temporaryDirectory
    guard folder.isFileURL else { throw CraftError.invalid("Raster scratch requires a local directory.") }
    let url = folder.appendingPathComponent("\(prefix)-\(UUID().uuidString).\(suffix)")
    let descriptor = url.withUnsafeFileSystemRepresentation {
      $0.map { open($0, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, S_IRUSR | S_IWUSR) } ?? -1
    }
    guard descriptor >= 0 else { throw RasterScratchFailure.io(operation: "creation", code: errno) }
    // The owning descriptor controls the lifetime, even after a failed edit.
    let removed = url.withUnsafeFileSystemRepresentation { $0.map { unlink($0) } ?? -1 }
    guard removed == 0 else {
      let code = errno
      close(descriptor)
      throw RasterScratchFailure.io(operation: "unlink", code: code)
    }
    fd = descriptor
  }

  deinit { close(fd) }
}

/// Copy once into an unlinked scratch file. The private mapping owns the bytes
/// independently of the user's file, of the temporary directory and of its reader.
public struct FileBackedSource: Sendable {
  public let data: Data
  private let retainedFingerprint: String?
  public var fingerprint: String { retainedFingerprint ?? LinkedSmartObjectSource.fingerprint(data) }

  public static func writing(maximumBytes: Int, _ write: (URL) throws -> Void) throws -> Self {
    guard (1...NativeArchive.maximumFileBytes).contains(maximumBytes) else {
      throw CraftError.invalid("Invalid generated source size limit.")
    }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("photato-source-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("source")
    try write(url)
    try Task.checkCancellation()
    guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, (1...maximumBytes).contains(size) else {
      throw CraftError.invalid("Generated source exceeds its file size budget.")
    }
    let data = try Data(contentsOf: url, options: .alwaysMapped)
    guard data.count == size else { throw CraftError.invalid("Incomplete generated source.") }
    return Self(data: data, retainedFingerprint: nil)
  }

  public static func copy(byteCount: Int, read: (Int, Int) throws -> Data) throws -> Data {
    try retain(byteCount: byteCount, read: read).data
  }

  public static func retain(byteCount: Int, fingerprinting: Bool = false, read: (Int, Int) throws -> Data) throws -> Self {
    guard byteCount > 0, byteCount <= NativeArchive.maximumFileBytes else {
      throw CraftError.invalid("Invalid file-backed source length.")
    }
    try Task.checkCancellation()
    let scratch = try ScratchDescriptor(prefix: "photato-source", suffix: "scratch")
    var digest = fingerprinting ? SHA256() : nil
    var offset = 0
    while offset < byteCount {
      try Task.checkCancellation()
      let length = min(64 * 1024, byteCount - offset)
      let data = try read(offset, length)
      guard data.count == length else { throw CraftError.invalid("Incomplete file-backed source.") }
      digest?.update(data: data)
      try data.withUnsafeBytes { buffer in
        var written = 0
        while written < length {
          try Task.checkCancellation()
          let amount = pwrite(scratch.fd, buffer.baseAddress!.advanced(by: written),
            length - written, off_t(offset + written))
          if amount < 0 && errno == EINTR { continue }
          guard amount > 0 else {
            throw RasterScratchFailure.io(operation: "source write", code: amount == 0 ? EIO : errno)
          }
          written += amount
        }
      }
      offset += length
    }
    try Task.checkCancellation()
    // Foundation Data may mutate uniquely owned storage. A writable private map
    // provides copy-on-write pages without changing the retained file.
    let address = mmap(nil, byteCount, PROT_READ | PROT_WRITE, MAP_PRIVATE, scratch.fd, 0)
    guard let address, address != MAP_FAILED else {
      throw RasterScratchFailure.io(operation: "source mapping", code: errno)
    }
    return Self(data: Data(bytesNoCopy: address, count: byteCount, deallocator: .custom { pointer, length in
      munmap(pointer, length)
    }), retainedFingerprint: digest.map { $0.finalize().map { String(format: "%02x", $0) }.joined() })
  }
}

public enum EmbeddedSourceBytes: Sendable {
  case memory(Data)
  case file(FileBackedSource)

  public var data: Data {
    switch self {
    case .memory(let data): data
    case .file(let source): source.data
    }
  }

  public var isFileBacked: Bool {
    if case .file = self { return true }
    return false
  }
  public var fingerprint: String {
    switch self {
    case .memory(let data): LinkedSmartObjectSource.fingerprint(data)
    case .file(let source): source.fingerprint
    }
  }
}

final class RasterScratchSegment: @unchecked Sendable {
  fileprivate let file: ScratchDescriptor
  let address: UnsafeMutableRawPointer
  let length: Int
  fileprivate init(file: ScratchDescriptor, address: UnsafeMutableRawPointer, length: Int) {
    self.file = file; self.address = address; self.length = length
  }
  deinit { munmap(address, length) }
}

/// A value-semantic tile. Immutable mappings are cheap values; reading a paged
/// index never allocates a per-tile object. Native Array COW isolates owned edits.
struct RasterTile: RandomAccessCollection, MutableCollection, Equatable, @unchecked Sendable {
  typealias Index = Int
  typealias Element = Pixel
  private var array: [Pixel]?
  private(set) var segment: RasterScratchSegment?
  private(set) var offset: Int = 0
  init(_ array: [Pixel]) { self.array = array }
  init(repeating pixel: Pixel, count: Int) { array = Array(repeating:pixel,count:count) }
  init(segment: RasterScratchSegment, offset: Int) { self.segment = segment; self.offset = offset }
  func index(after i: Int) -> Int { i + 1 }
  func index(before i: Int) -> Int { i - 1 }
  func index(_ i: Int, offsetBy n: Int) -> Int { i + n }
  func distance(from start: Int, to end: Int) -> Int { end - start }
  var startIndex: Int { 0 }
  var endIndex: Int { array?.count ?? TileArchive.pixelCount }
  var isBacked: Bool { segment != nil }
  var residentBytes: Int { (array?.count ?? 0) * MemoryLayout<Pixel>.stride }
  var identity: UInt { withUnsafeBufferPointer { UInt(bitPattern:$0.baseAddress!) } }
  private mutating func makeMutable() {
    if array == nil {
      array = withUnsafeBufferPointer { Array($0) }
      segment = nil; offset = 0
    }
  }
  subscript(index: Int) -> Pixel {
    get {
      precondition(index >= 0 && index < endIndex)
      if let array { return array[index] }
      return segment!.address.advanced(by:offset).assumingMemoryBound(to:Pixel.self)[index]
    }
    _modify {
      precondition(index >= 0 && index < endIndex)
      makeMutable(); yield &array![index]
    }
  }
  func withUnsafeBufferPointer<T>(_ body: (UnsafeBufferPointer<Pixel>) throws -> T) rethrows -> T {
    if let array { return try array.withUnsafeBufferPointer(body) }
    let segment = segment!
    return try withExtendedLifetime(segment) {
      try body(UnsafeBufferPointer(start:segment.address.advanced(by:offset).assumingMemoryBound(to:Pixel.self),count:TileArchive.pixelCount))
    }
  }
  func sharesSamples(with other: Self) -> Bool {
    guard count == other.count else { return false }
    return withUnsafeBufferPointer { left in
      other.withUnsafeBufferPointer { right in left.baseAddress == right.baseAddress }
    }
  }
  mutating func replaceSubrange<C: Collection>(_ range: Range<Int>, with values: C) where C.Element == Pixel {
    makeMutable(); array!.replaceSubrange(range,with:values)
  }
  static func == (lhs: Self, rhs: Self) -> Bool {
    if let a=lhs.segment, a === rhs.segment, lhs.offset == rhs.offset { return true }
    return lhs.withUnsafeBufferPointer { a in rhs.withUnsafeBufferPointer { b in
      a.baseAddress == b.baseAddress || a.elementsEqual(b)
    } }
  }
}


extension CraftDocument {
  public var nativeComponentLogicalBytes: Int { layers.reduce(0) { $0 + ($1.nativeMode?.logicalSampleBytes ?? 0) } }
  public var mappedNativeComponentVirtualBytes: Int { layers.reduce(0) { $0 + ($1.nativeMode?.mappedComponentVirtualBytes ?? 0) } }
  /// Conservative sum of referenced mapped tile samples, not physical disk usage
  /// or resident pages; repeated shared surfaces can count the same backing twice.
  public var mappedRasterBytes: Int {
    var bytes = 0
    func account(_ s: Surface) { bytes += s.mappedBytes }
    for layer in layers {
      bytes += layer.nativeMode?.mappedComponentSampleBytes ?? 0
      if case .raster(let s) = layer.content { account(s) }
      if let s = layer.mask { account(s) }
      if let coverage = layer.vectorMask?.importedCoverage {
        account(coverage.samples)
        if let selection = coverage.mergedSelection { account(selection.samples) }
      }
      if let s = layer.smartFilters?.mask { account(s) }
      for s in layer.video?.frames.storedSurfaces ?? [] { account(s) }
    }
    for channel in alphaChannels ?? [] { account(channel.pixels) }
    if let quickMask { account(quickMask.pixels) }
    for pattern in patterns ?? [] { account(pattern.surface) }
    for image in variables?.images ?? [] { account(image.pixels) }
    bytes += selectionMask?.mappedBytes ?? 0
    return bytes
  }
}

extension CraftDocument {
  /// Referenced immutable runtime-index pages, separate from sample pages and RSS.
  public var mappedRasterIndexBytes:Int {
    var bytes=0
    func account(_ s:Surface){bytes+=s.mappedTileIndexBytes}
    for layer in layers {
      bytes += layer.nativeMode?.mappedComponentIndexBytes ?? 0
      if case .raster(let s)=layer.content {account(s)}
      if let s=layer.mask {account(s)};if let s=layer.smartFilters?.mask {account(s)}
      if let coverage = layer.vectorMask?.importedCoverage {
        account(coverage.samples)
        if let selection = coverage.mergedSelection { account(selection.samples) }
      }
      for s in layer.video?.frames.storedSurfaces ?? [] {account(s)}
    }
    for c in alphaChannels ?? [] {account(c.pixels)}
    if let quickMask {account(quickMask.pixels)}
    for p in patterns ?? [] {account(p.surface)}
    for image in variables?.images ?? [] {account(image.pixels)}
    bytes += selectionMask?.mappedIndexBytes ?? 0
    return bytes
  }
}
