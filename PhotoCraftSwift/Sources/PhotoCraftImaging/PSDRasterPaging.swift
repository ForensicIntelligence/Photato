import Darwin
import Foundation
import PhotoCraftCore

/// A shared bound for retained metadata, distinct from streamed channel bytes.
final class PSDMetadataBudget {
  private var remaining = PSDCodec.maximumMetadataBytes
  func reserve(_ bytes:Int) throws {
    guard bytes >= 0,bytes <= remaining else {throw CraftError.invalid("Photoshop retained metadata exceeds its memory budget.")}
    remaining -= bytes
  }
}

enum PSDRasterPaging {
  static let patchWidth = 2048
  final class Context {
    let backing:RasterTileStore
    private var remaining:Int?
    init(heapByteLimit:Int? = nil,scratchByteLimit:Int = RasterTileStore.defaultMaximumBytes,
      sharedBacking: RasterTileStore? = nil) throws {
      if let heapByteLimit,heapByteLimit < PSDCodec.pagedWorkingHeapReserveBytes {throw CraftError.invalid("Photoshop row/patch workspace exceeds its heap budget.")}
      backing=try sharedBacking ?? RasterTileStore(maximumBytes:scratchByteLimit)
      remaining=heapByteLimit.map {$0-PSDCodec.pagedWorkingHeapReserveBytes}
    }
    func admitRetainedSource(bytes: Int) throws {
      guard let limit = remaining else { return }
      guard bytes <= limit else { throw CraftError.invalid("Photoshop originals exceed the configured heap budget.") }
      remaining = limit - bytes
    }
    func admitRaster(bytes:Int) throws {
      if let limit=remaining {
        guard bytes >= 0,bytes % 65536 == 0 else {throw CraftError.invalid("Invalid Photoshop raster heap admission.")}
        let tiles=bytes/65536
        let estimate=tiles < Surface.pagedIndexMinimumTiles ? tiles*Surface.smallMappedReferenceAdmissionBytes
          : Surface.runtimeIndexWriteBufferBytes+512+((tiles+1023)/1024)*128
        guard estimate <= limit else {throw CraftError.invalid("Photoshop tile metadata exceeds the configured heap budget.")}
        remaining=limit-estimate
      }
    }
    func admitComponents(width:Int,height:Int,count:Int,bytesPerSample:Int) throws {
      guard width>0,height>0,width<=Surface.maxDimension,height<=Surface.maxDimension,
        width<=Surface.maxPixels/height,(2...5).contains(count),[1,2,4].contains(bytesPerSample) else {
        throw CraftError.invalid("Invalid Photoshop component workspace.")
      }
      if let limit=remaining {
        let blocks=(width*height+4095)/4096
        let estimate=count*((blocks+7)/8+2*4096*bytesPerSample+1024)
        guard estimate<=limit else {throw CraftError.invalid("Photoshop component workspace exceeds its heap budget.")}
        remaining=limit-estimate
      }
    }
  }
  /// Interleaved layer readers allow a64-row staging window. No full raster or
  /// whole strip of Float32 pixels is retained in heap memory, even at300000 px.
  static func layer(width:Int,height:Int,depth:PixelDepth,components:Int,
    fill:Pixel = .clear,mask:Bool = false,sourceDepth:Int? = nil,clampMask:Bool = true,skipImplicitDefault:Bool = false,context:Context,
    rows:(Int)throws->[[UInt8]]) throws -> Surface {
    let bits=sourceDepth ?? (depth == .u8 ? 8:depth == .u16 ? 16:32)
    let encoding:SurfaceColorEncoding = depth == .f32 && !mask ? .linearRGB:.sRGB
    let builder=try Surface.PagedBuilder(width:width,height:height,depth:depth,fill:fill,colorEncoding:encoding,backing:context.backing)
    let stripe=try PSDPlaneScratch(width:width,height:min(64,height),depth:bits,components:components)
    for y in stride(from:0,to:height,by:64) {
      let h=min(64,height-y)
      for py in 0..<h {
        try Task.checkCancellation();let values=try rows(y+py)
        guard values.count == components else {throw CraftError.invalid("Missing Photoshop staging plane.")}
        for c in 0..<components {try stripe.write(values[c],row:py,component:c)}
      }
      try appendBand(stripe,to:builder,width:width,originY:y,storedY:0,height:h,depth:depth,fill:fill,mask:mask,merged:false,clampMask:clampMask,skipImplicitDefault:skipImplicitDefault)
    }
    return try builder.finish()
  }

  /// Retain only tiles that differ from the implicit RGB(A) or numeric gray sample.
  static func sparseLayer(width: Int, height: Int, depth: PixelDepth,
    channels: [PSDChannelReader], context: Context, invertMask: Bool = false,
    clampMask: Bool = false, mergedTransparency: Bool = false) throws -> Surface {
    let bits = depth == .u8 ? 8 : depth == .u16 ? 16 : 32
    let components = channels.count, sampleSize = bits / 8, side = Surface.tileSide
    let isMask = components == 1
    let linear = depth == .f32 && !isMask
    let maximumCode: Float = depth == .u8 ? 255 : 65535
    func gray(_ sample: Float) -> Pixel {
      let value: Float
      if invertMask {
        value = depth == .f32 ? 1 - sample : (maximumCode - (sample * maximumCode).rounded()) / maximumCode
      } else { value = clampMask ? unit(sample) : sample }
      return Pixel(value, value, value)
    }
    let columnCount = (width + side - 1) / side
    let sampleCount = min(height, 7)
    let sampleRows = (0..<sampleCount).map { $0 * (height - 1) / max(1, sampleCount - 1) }
    // ZIP is sequential. Keep a bounded prefix for inspection and reuse those
    // decoded rows as the first stripe is assembled. Seekable planes still sample
    // across the entire height without advancing their live cursors.
    let prefixCount = min(sampleCount, max(1, (6 * 1024 * 1024) / (width * sampleSize * components)))
    var prefetched = [[[UInt8]]](repeating: [], count: components)
    let samples = try channels.enumerated().map { index, channel in
      try representativeSample(width: width, sampleSize: sampleSize) { observe in
        if channel.hasSeekableRows {
          try channel.inspectPlaneRows(at: sampleRows, height: height, observe)
        } else {
          for _ in 0..<prefixCount {
            let row = try channel.nextRow()
            prefetched[index].append(row)
            observe(row)
          }
        }
      }
    }
    let numeric = try samples.map { try PSDChannelCodec.sample($0, 0, depth: bits) }
    let storedDefault = isMask ? gray(numeric[0])
      : Pixel(numeric[0], numeric[1], numeric[2], components == 4 ? numeric[3] : 1)
    let implicit = mergedTransparency ? PSDMergedSample.decode(storedDefault) : storedDefault
    let encoding: SurfaceColorEncoding = linear ? .linearRGB : .sRGB
    let seed = try Surface(width: 1, height: 1, depth: depth, colorEncoding: encoding)
    let template = try seed.reframedImplicitValue(width: width, height: height, sample: implicit, linear: linear)
    let fill = linear ? template.linearDefaultPixel : template.defaultPixel
    let defaultChannels = mergedTransparency ? storedDefault : fill
    let uniformRows = samples.map { PSDChannelWriter.repeating(Data($0), count: width) }
    let tileRowBytes = side * sampleSize
    let builder = try Surface.PagedBuilder(template: template, backing: context.backing)
    let stripe = try PSDPlaneScratch(width: width, height: min(side, height), depth: bits, components: components)
    var packets = [Data?](repeating: nil, count: components)
    for y in stride(from: 0, to: height, by: side) {
      let rows = min(side, height - y)
      var touched = [Bool](repeating: false, count: columnCount)
      var staged = [Bool](repeating: false, count: rows * components)
      for py in 0..<rows {
        try Task.checkCancellation()
        for component in channels.indices {
          let different: [UInt8]?
          let uniform = uniformRows[component]
          if y == 0, py < prefetched[component].count {
            let row = prefetched[component][py]
            different = markChangedColumns(row, uniform: uniform, tileRowBytes: tileRowBytes, touched: &touched) ? nil : row
          } else {
            different = try channels[component].nextSparseRow(uniformPacket: &packets[component]) { row in
              markChangedColumns(row, uniform: uniform, tileRowBytes: tileRowBytes, touched: &touched)
            }
          }
          if let different {
            try stripe.write(different, row: py, component: component)
            staged[py * components + component] = true
          }
        }
      }
      if y == 0 { prefetched = [] }
      for column in touched.indices where touched[column] {
        try Task.checkCancellation()
        let x = column * side
        var patch = try template.reframedImplicitValue(width: min(side, width - x), height: rows)
        for py in 0..<rows {
          let row = py * components
          if !staged[row..<row + components].contains(true) { continue }
          for px in 0..<patch.width {
            func sample(_ component: Int, _ fallback: Float) throws -> Float {
              staged[row + component] ? try stripe.sample(x: x + px, y: py, component: component) : fallback
            }
            let pixel: Pixel
            if isMask {
              pixel = try gray(stripe.sample(x: x + px, y: py, component: 0))
            } else {
              let stored = try Pixel(sample(0, defaultChannels.r), sample(1, defaultChannels.g),
                sample(2, defaultChannels.b), components == 4 ? sample(3, defaultChannels.a) : 1)
              pixel = mergedTransparency ? PSDMergedSample.decode(stored) : stored
            }
            if pixel.hasSameBits(as: fill) { continue }
            if linear { patch.setLinearPixel(x: px, y: py, pixel) }
            else { patch.setPixel(x: px, y: py, pixel) }
          }
        }
        try builder.append(patch, atX: x, atY: y)
      }
    }
    return try builder.finish()
  }

  static func representativeSample(width: Int, sampleSize: Int,
    inspect: (([UInt8]) -> Void) throws -> Void) rethrows -> [UInt8] {
    var votes = [[UInt8]: Int]()
    var mode = [UInt8](), maximum = 0
    let reads = min(width, 33)
    try inspect { row in
      for sample in 0..<reads {
        let offset = (sample * (width - 1) / max(1, reads - 1)) * sampleSize
        let bytes = Array(row[offset..<offset + sampleSize])
        let count = votes[bytes, default: 0] + 1
        votes[bytes] = count
        if count > maximum { mode = bytes; maximum = count }
      }
    }
    return mode
  }

  /// Return true only when the complete row was equal to the implicit bytes.
  private static func markChangedColumns(_ row: [UInt8], uniform: Data,
    tileRowBytes: Int, touched: inout [Bool]) -> Bool {
    row.withUnsafeBytes { source in
      uniform.withUnsafeBytes { expected in
        let actual = source.baseAddress!, pattern = expected.baseAddress!
        if memcmp(actual, pattern, source.count) == 0 { return true }
        for column in touched.indices {
          let offset = column * tileRowBytes
          let count = min(tileRowBytes, source.count - offset)
          if memcmp(actual.advanced(by: offset), pattern.advanced(by: offset), count) != 0 {
            touched[column] = true
          }
        }
        return false
      }
    }
  }

  /// A flattened ZIP composite is one channel-major stream. Stage its raw planes
  /// in private disk storage before assembling ordered bounded raster patches.
  static func merged(width:Int,height:Int,depth:PixelDepth,components:Int,
    transparency:Bool,context:Context,reader:PSDChannelReader) throws -> Surface {
    let bits=depth == .u8 ? 8:depth == .u16 ? 16:32
    let planes=try PSDPlaneScratch(width:width,height:height,depth:bits,components:components)
    for c in 0..<components {for y in 0..<height {try planes.write(reader.nextRow(),row:y,component:c)}}
    let fill=Pixel(0,0,0,1),builder=try Surface.PagedBuilder(width:width,height:height,depth:depth,fill:fill,
      colorEncoding:bits == 32 ? .linearRGB:.sRGB,backing:context.backing)
    for y in stride(from:0,to:height,by:64) {
      try appendBand(planes,to:builder,width:width,originY:y,storedY:y,height:min(64,height-y),depth:depth,fill:fill,mask:false,merged:transparency)
    }
    return try builder.finish()
  }
  static func appendMaskIntervalBand(_ planes: PSDPlaneScratch, to builder: Surface.PagedBuilder,
    width: Int, y: Int, height: Int
  ) throws {
    try appendBand(planes, to: builder, width: width, originY: y, storedY: 0, height: height,
      depth: .u8, fill: Pixel(0, 1, 0), mask: false, merged: false, skipImplicitDefault: true)
  }

  private static func appendBand(_ planes:PSDPlaneScratch,to builder:Surface.PagedBuilder,
    width:Int,originY:Int,storedY:Int,height:Int,depth:PixelDepth,fill:Pixel,mask:Bool,merged:Bool,clampMask:Bool = true,skipImplicitDefault:Bool = false) throws {
    let linear=depth == .f32 && !mask
    for x in stride(from:0,to:width,by:patchWidth) {
      var patch=try Surface(width:min(patchWidth,width-x),height:height,depth:depth,fill:fill,
        colorEncoding:linear ? .linearRGB:.sRGB)
      for py in 0..<height {
        try Task.checkCancellation()
        for px in 0..<patch.width {
          let p:Pixel
          if mask {let sample=try planes.sample(x:x+px,y:storedY+py,component:0),v=clampMask ? unit(sample):sample;p=Pixel(v,v,v)}
          else {
            let alpha=planes.components == 4 ? try planes.sample(x:x+px,y:storedY+py,component:3):1
            let value=try Pixel(planes.sample(x:x+px,y:storedY+py,component:0),planes.sample(x:x+px,y:storedY+py,component:1),planes.sample(x:x+px,y:storedY+py,component:2),alpha)
            p=merged ? PSDMergedSample.decode(value):value
          }
          // Keep uniform default regions implicit instead of creating redundant
          // tiles. Bit comparison preserves signed-zero/HDR distinctions.
          if skipImplicitDefault && p.hasSameBits(as: fill) { continue }
          if linear {patch.setLinearPixel(x:px,y:py,p)} else {patch.setPixel(x:px,y:py,p)}
        }
      }
      try builder.append(patch,atX:x,atY:originY)
    }
  }
}

/// Readonly mapping, explicit checked writes and immediate unlink avoid exposing
/// mutable paths or taking writable-mmap faults when scratch storage is full.
final class PSDPlaneScratch {
  let width:Int,height:Int,depth:Int,components:Int
  let byteCount:Int
  private let rowBytes:Int
  private let planeCount: Int
  private let interleaved: Bool
  private let fd:Int32
  private let address:UnsafeMutableRawPointer
  init(width:Int,height:Int,depth:Int,components:Int,directory:URL? = nil, interleaved: Bool = false) throws {
    try Task.checkCancellation()
    let count=try PSDChannelCodec.streamByteCount(width:width,height:height,depth:depth,channels:components)
    guard interleaved || [1,3,4].contains(components),count <= RasterTileStore.defaultMaximumBytes else {throw CraftError.invalid("Photoshop raw-plane staging exceeds its disk budget.")}
    let folder=directory ?? FileManager.default.temporaryDirectory
    guard folder.isFileURL else {throw CraftError.invalid("Photoshop staging requires a local directory.")}
    let url=folder.appendingPathComponent("photato-photoshop-planes-\(UUID().uuidString).tmp")
    let descriptor=url.withUnsafeFileSystemRepresentation {open($0!,O_RDWR|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0o600)}
    guard descriptor >= 0 else {throw RasterScratchFailure.io(operation:"Photoshop staging creation",code:errno)}
    guard url.withUnsafeFileSystemRepresentation({unlink($0!)}) == 0 else {let code=errno;close(descriptor);throw RasterScratchFailure.io(operation:"Photoshop staging unlink",code:code)}
    guard ftruncate(descriptor,off_t(count)) == 0 else {let code=errno;close(descriptor);throw RasterScratchFailure.io(operation:"Photoshop staging growth",code:code)}
    let mapping=mmap(nil,count,PROT_READ,MAP_SHARED,descriptor,0)
    guard let mapping,mapping != MAP_FAILED else {let code=errno;close(descriptor);throw RasterScratchFailure.io(operation:"Photoshop staging mapping",code:code)}
    self.width=width;self.height=height;self.depth=depth;self.components=components
    planeCount = interleaved ? 1 : components
    self.interleaved = interleaved
    byteCount=count;rowBytes=width*(depth/8)*(interleaved ? components : 1);fd=descriptor;address=mapping
    _ = madvise(mapping,count,MADV_SEQUENTIAL)
  }
  deinit {munmap(address,byteCount);close(fd)}
  func write(_ bytes:[UInt8],row:Int,component:Int) throws {
    try Task.checkCancellation()
    guard (0..<height).contains(row),(0..<components).contains(component),bytes.count == rowBytes else {throw CraftError.invalid("Invalid Photoshop staging row.")}
    if depth == 32 {for x in 0..<rowBytes/4 {_ = try PSDChannelCodec.sample(bytes,x,depth:depth)}}
    try writeSegment(bytes[...], row: row, component: component, byteOffset: 0)
  }
  func writeSegment(_ bytes: ArraySlice<UInt8>, row: Int, component: Int, byteOffset: Int) throws {
    try Task.checkCancellation()
    guard (0..<height).contains(row), (0..<planeCount).contains(component),
      (0...rowBytes).contains(byteOffset), bytes.count <= rowBytes - byteOffset else {
      throw CraftError.invalid("Invalid Photoshop staging row segment.")
    }
    try bytes.withUnsafeBytes { buffer in
      var done=0
      while done < buffer.count {
        try Task.checkCancellation()
        let size=min(65536,buffer.count-done)
        let n=pwrite(fd,buffer.baseAddress!.advanced(by:done),size,off_t((component*height+row)*rowBytes+byteOffset+done))
        if n < 0 && errno == EINTR {continue}
        guard n > 0 else {throw RasterScratchFailure.io(operation:"Photoshop staging write",code:n == 0 ? EIO:errno)}
        done += n
      }
    }
  }
  func rawRow(_ row: Int, plane: Int) throws -> [UInt8] {
    guard (0..<height).contains(row), (0..<planeCount).contains(plane) else {
      throw CraftError.invalid("Invalid Photoshop staging row.")
    }
    let offset = (plane * height + row) * rowBytes
    return Array(UnsafeRawBufferPointer(start: address.advanced(by: offset), count: rowBytes))
  }
  func sample(x:Int,y:Int,component:Int) throws -> Float {
    guard (0..<width).contains(x),(0..<height).contains(y),(0..<components).contains(component) else {throw CraftError.invalid("Invalid Photoshop staging sample.")}
    let offset = interleaved ? y * rowBytes + (x * components + component) * (depth / 8)
      : (component * height + y) * rowBytes + x * (depth / 8)
    switch depth {
    case 8:return Float(address.load(fromByteOffset:offset,as:UInt8.self))/255
    case 16:return Float(UInt16(bigEndian:address.loadUnaligned(fromByteOffset:offset,as:UInt16.self)))/65535
    default:
      let value=Float(bitPattern:UInt32(bigEndian:address.loadUnaligned(fromByteOffset:offset,as:UInt32.self)))
      guard value.isFinite else {throw CraftError.invalid("Non-finite Photoshop staging sample.")};return value
    }
  }
}
