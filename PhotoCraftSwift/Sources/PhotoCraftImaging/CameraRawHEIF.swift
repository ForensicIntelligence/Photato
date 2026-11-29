import CoreMedia
import CoreVideo
import Foundation
import PhotoCraftCore
import VideoToolbox

/// Decodes full-range SDR HEIF to RGB16 before applying Camera Raw adjustments.
enum CameraRawHEIF {
  private struct Siting: Equatable {
    let x: Float
    let y: Float

    private static let positions: [String: Self] = [
      kCVImageBufferChromaLocation_Left as String: .init(x: 0, y: 0.5),
      kCVImageBufferChromaLocation_Center as String: .init(x: 0.5, y: 0.5),
      kCVImageBufferChromaLocation_TopLeft as String: .init(x: 0, y: 0),
      kCVImageBufferChromaLocation_Top as String: .init(x: 0.5, y: 0),
      kCVImageBufferChromaLocation_BottomLeft as String: .init(x: 0, y: 1),
      kCVImageBufferChromaLocation_Bottom as String: .init(x: 0.5, y: 1),
    ]

    static func from(_ image: CVPixelBuffer) -> Self? {
      let location = CVBufferCopyAttachment(image, kCVImageBufferChromaLocationTopFieldKey, nil) as? String
        ?? (kCVImageBufferChromaLocation_Left as String)
      return positions[location]
    }

    static func samples(_ coordinate: Int, offset: Float, count: Int) -> (first: Int, second: Int, weight: Float) {
      let sample = (Float(coordinate) - offset) * 0.5
      let first = Int(floor(sample))
      return (max(0, first), min(count-1, first+1), sample-Float(first))
    }
  }

  private struct Planes {
    let width: Int
    let height: Int
    let chromaWidth: Int
    let chromaHeight: Int
    var luma: Data
    var chroma: Data

    init(width: Int, height: Int) {
      self.width = width
      self.height = height
      chromaWidth = (width + 1) / 2
      chromaHeight = (height + 1) / 2
      luma = Data(count: width * height)
      chroma = Data(count: 2 * chromaWidth * chromaHeight)
    }

    mutating func place(_ decoded: CVPixelBuffer, atX x: Int, y: Int, width: Int, height: Int) throws {
      guard CVPixelBufferGetPixelFormatType(decoded) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        CVPixelBufferGetPlaneCount(decoded) == 2,
        CVPixelBufferLockBaseAddress(decoded, .readOnly) == kCVReturnSuccess else {
        throw CraftError.invalid("Could not read the decoded HEIF image planes.")
      }
      defer { CVPixelBufferUnlockBaseAddress(decoded, .readOnly) }

      func copy(_ index: Int, to storage: inout Data, stride: Int, x: Int, y: Int,
        rows: Int, columns: Int, bytesPerSample: Int) throws {
        guard let from = CVPixelBufferGetBaseAddressOfPlane(decoded, index),
          CVPixelBufferGetWidthOfPlane(decoded, index) >= columns,
          CVPixelBufferGetHeightOfPlane(decoded, index) >= rows else {
          throw CraftError.invalid("The decoded HEIF tile does not match its spatial extent.")
        }
        let pitch = CVPixelBufferGetBytesPerRowOfPlane(decoded, index)
        let rowBytes = columns * bytesPerSample
        storage.withUnsafeMutableBytes { destination in
          guard let to = destination.baseAddress else { return }
          for row in 0..<rows {
            to.advanced(by: (y + row) * stride + x * bytesPerSample)
              .copyMemory(from: from.advanced(by: row * pitch), byteCount: rowBytes)
          }
        }
      }
      try copy(0, to: &luma, stride: self.width, x: x, y: y, rows: height, columns: width, bytesPerSample: 1)
      try copy(1, to: &chroma, stride: chromaWidth * 2, x: x / 2, y: y / 2,
        rows: (height + 1) / 2, columns: (width + 1) / 2, bytesPerSample: 2)
    }

    func surface(matrix: Int, siting: Siting) throws -> Surface {
      let redFromCr: Float = matrix == 1 ? 1.5748 : 1.402
      let blueFromCb: Float = matrix == 1 ? 1.8556 : 1.772
      let greenFromCb: Float = matrix == 1 ? 0.187324 : 0.344136
      let greenFromCr: Float = matrix == 1 ? 0.468124 : 0.714136
      let columns = (0..<width).map { Siting.samples($0, offset: siting.x, count: chromaWidth) }
      return try luma.withUnsafeBytes { yBytes in
        try chroma.withUnsafeBytes { uvBytes in
          let yValues = yBytes.bindMemory(to: UInt8.self)
          let uv = uvBytes.bindMemory(to: UInt8.self)

          func band(start: Int, rows: Int) throws -> Surface {
            var result = try Surface(width: width, height: rows, depth: .u16)
            for row in 0..<rows {
              try Task.checkCancellation()
              let y = start + row
              let (lower, upper, vertical) = Siting.samples(y, offset: siting.y, count: chromaHeight)
              for x in 0..<width {
                let (left, right, horizontal) = columns[x]
                func sample(_ channel: Int) -> Float {
                  let a = Float(uv[(lower * chromaWidth + left) * 2 + channel])
                  let b = Float(uv[(lower * chromaWidth + right) * 2 + channel])
                  let c = Float(uv[(upper * chromaWidth + left) * 2 + channel])
                  let d = Float(uv[(upper * chromaWidth + right) * 2 + channel])
                  let first = a + (b - a) * horizontal
                  let second = c + (d - c) * horizontal
                  return first + (second - first) * vertical - 127.5
                }
                let cb = sample(0), cr = sample(1), luma = Float(yValues[y * width + x])
                result.setPixel(x: x, y: row,
                  Pixel((luma + redFromCr * cr) / 255, (luma - greenFromCb * cb - greenFromCr * cr) / 255,
                    (luma + blueFromCb * cb) / 255, 1))
              }
            }
            return result
          }
          if width <= Surface.maximumDensePixels / height { return try band(start: 0, rows: height) }
          let result = try Surface.PagedBuilder(width: width, height: height, depth: .u16)
          for y in stride(from: 0, to: height, by: Surface.tileSide) {
            try result.append(band(start: y, rows: min(Surface.tileSide, height-y)), atX: 0, atY: y)
          }
          return try result.finish()
        }
      }
    }
  }

  /// Unsupported sample layouts keep the existing ImageIO decode.
  static func surface(_ data: Data, width: Int, height: Int) throws -> Surface? {
    guard let image = try? HEIFPrimaryImage(data), image.width == width, image.height == height else { return nil }
    var output = Planes(width: width, height: height)
    var referenceSiting: Siting?
    for (index, tile) in image.tiles.enumerated() {
      try Task.checkCancellation()
      guard let decoded = decode(tile, matrix: image.matrix), let siting = Siting.from(decoded),
        referenceSiting == nil || referenceSiting == siting else { return nil }
      referenceSiting = siting
      let x = (index % image.columns) * tile.width
      let y = (index / image.columns) * tile.height
      try output.place(decoded, atX: x, y: y, width: min(tile.width, width-x), height: min(tile.height, height-y))
    }
    guard let referenceSiting else { return nil }
    return try output.surface(matrix: image.matrix, siting: referenceSiting)
  }

  private final class DecodedFrame: @unchecked Sendable {
    private let lock = NSLock()
    private var image: CVPixelBuffer?
    func set(_ value: CVPixelBuffer?) { lock.withLock { image = value } }
    func result() -> CVPixelBuffer? { lock.withLock { image } }
  }

  private static func parameterSets(_ configuration: Data) throws -> [Range<Int>] {
    var reader = HEIFPrimaryImage.Reader(configuration, 22..<configuration.count)
    let arrays = try reader.number(1)
    var result: [Range<Int>] = []
    for _ in 0..<arrays {
      let type = try reader.number(1) & 63
      let units = try reader.number(2)
      for _ in 0..<units {
        let size = try reader.number(2)
        let range = try reader.bytes(size)
        if size >= 2, [32,33,34].contains(type) { result.append(range) }
      }
    }
    return result
  }

  private static func decode(_ tile: HEIFPrimaryImage.Tile, matrix: Int) -> CVPixelBuffer? {
    let matrixValue = matrix == 1 ? kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2 : kCMFormatDescriptionYCbCrMatrix_ITU_R_601_4
    let extensions = [
      kCMFormatDescriptionExtension_YCbCrMatrix: matrixValue,
      kCMFormatDescriptionExtension_FullRangeVideo: true,
    ] as CFDictionary
    let configuration = tile.configuration
    guard let ranges = try? parameterSets(configuration), ranges.count >= 2 else { return nil }
    let nalLength = Int32(configuration[21] & 3) + 1
    guard [1,2,4].contains(nalLength) else { return nil }
    var description: CMFormatDescription?
    let described = configuration.withUnsafeBytes { bytes in
      let base = bytes.bindMemory(to: UInt8.self).baseAddress!
      let pointers = ranges.map { base.advanced(by: $0.lowerBound) }
      return CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: pointers.count,
        parameterSetPointers: pointers, parameterSetSizes: ranges.map(\.count), nalUnitHeaderLength: nalLength,
        extensions: extensions, formatDescriptionOut: &description)
    }
    guard described == noErr, let description else { return nil }
    var block: CMBlockBuffer?
    let size = tile.sample.count
    guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil,
      customBlockSource: nil, offsetToData: 0, dataLength: size, flags: UInt32(kCMBlockBufferAssureMemoryNowFlag),
      blockBufferOut: &block) == noErr, let block else { return nil }
    let copied = tile.sample.withUnsafeBytes { bytes in
      guard let address = bytes.baseAddress else { return OSStatus(kCMBlockBufferBadLengthParameterErr) }
      return CMBlockBufferReplaceDataBytes(with: address, blockBuffer: block, offsetIntoDestination: 0, dataLength: size)
    }
    guard copied == noErr else { return nil }
    var sample: CMSampleBuffer?
    guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: description,
      sampleCount: 1, sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
      sampleSizeArray: [size], sampleBufferOut: &sample) == noErr, let sample else { return nil }
    var decoder: VTDecompressionSession?
    let options = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange] as CFDictionary
    guard VTDecompressionSessionCreate(allocator: nil, formatDescription: description,
      decoderSpecification: nil, imageBufferAttributes: options, outputCallback: nil,
      decompressionSessionOut: &decoder) == noErr, let decoder else { return nil }
    defer { VTDecompressionSessionInvalidate(decoder) }
    let frame = DecodedFrame()
    let submitted = VTDecompressionSessionDecodeFrame(decoder, sampleBuffer: sample, flags: [], infoFlagsOut: nil) {
      status, _, pixels, _, _ in
      if status == noErr { frame.set(pixels) }
    }
    guard submitted == noErr, VTDecompressionSessionWaitForAsynchronousFrames(decoder) == noErr else { return nil }
    return frame.result()
  }
}
