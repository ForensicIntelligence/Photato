import CoreGraphics
import CoreVideo
import Foundation
import PhotoCraftCore
import Vision

/// Injectable only for validation; production always uses Apple's local Vision model.
public protocol ForegroundDetecting: Sendable {
  func mask(for image: Surface) async throws -> SelectionMask
}

/// Distinguishes a valid image with no foreground subject from a failed model request.
public protocol OptionalForegroundDetecting: ForegroundDetecting {
  func maskIfPresent(for image: Surface) async throws -> SelectionMask?
}

public protocol ObjectDetecting: Sendable {
  func mask(for image:Surface,at point:PathPoint) async throws -> SelectionMask
}

public protocol RegionObjectsDetecting: Sendable {
  func mask(for image: Surface, guidedBy region: SelectionMask) async throws -> SelectionMask
}

package protocol OptionalRegionObjectsDetecting: RegionObjectsDetecting {
  func maskIfPresent(for image: Surface, guidedBy region: SelectionMask) async throws -> SelectionMask?
}

public struct VisionForegroundDetector: OptionalForegroundDetecting, ObjectDetecting, AllObjectsDetecting, OptionalRegionObjectsDetecting {
  public init() {}
  // Vision explicitly supports cancelling requests while perform is in progress.
  private final class Request: @unchecked Sendable {
    let value = VNGenerateForegroundInstanceMaskRequest()
  }
  public func mask(for image: Surface) async throws -> SelectionMask {try await detect(image, point:nil, allObjects:false)[0].mask}
  public func mask(for image:Surface,at point:PathPoint) async throws -> SelectionMask {try await detect(image, point:point, allObjects:false)[0].mask}
  public func masks(for image:Surface) async throws -> [DetectedObjectMask] {try await detect(image,point:nil,allObjects:true)}
  public func masksIfPresent(for image: Surface) async throws -> [DetectedObjectMask] {
    try await detect(image, point: nil, allObjects: true, allowEmpty: true)
  }
  public func maskIfPresent(for image: Surface) async throws -> SelectionMask? {
    try await detect(image, point: nil, allObjects: false, allowEmpty: true).first?.mask
  }
  public func mask(for image: Surface, guidedBy region: SelectionMask) async throws -> SelectionMask {
    try checkGuide(region, in: image)
    return try await detect(image, point: nil, allObjects: false, region: region)[0].mask
  }

  package func maskIfPresent(for image: Surface, guidedBy region: SelectionMask) async throws -> SelectionMask? {
    try checkGuide(region, in: image)
    return try await detect(image, point: nil, allObjects: false, allowEmpty: true, region: region).first?.mask
  }

  private func checkGuide(_ region: SelectionMask, in image: Surface) throws {
    guard image.width == region.width, image.height == region.height, region.bounds != nil else {
      throw CraftError.invalid("Object analysis requires a guide matching the image.")
    }
  }

  private func detect(_ image:Surface,point:PathPoint?,allObjects:Bool,allowEmpty:Bool = false,
    region: SelectionMask? = nil) async throws -> [DetectedObjectMask] {
    try ForegroundSelection.checkSize(image.width, image.height)
    if let point {guard point.x.isFinite,point.y.isFinite,point.x>=0,point.y>=0,point.x<Double(image.width),point.y<Double(image.height) else {throw CraftError.invalid("Click inside the image to select an object.")}}

    // Whole-image Select Subject / Remove Background uses the 3-stage Hybrid Pipeline:
    // 1. Alpha-safe border analysis + Apple Vision (Instance + Person Segmentation)
    // 2. Native-resolution Uniform-Backdrop Matting with Vision-protected interior counter punch-out
    //    (preserves multi-element logos/typography/illustrations + eyes/teeth while removing letter holes)
    // 3. Local MIT BiRefNet-Lite CoreML matting (0.75s on Apple Silicon) fused with Vision Person
    //    for natural photos, studio portraits, hair, and transparent watercolor illustrations.
    if point == nil && !allObjects && region == nil {
      if let hybrid = try await detectHybridForeground(image, allowEmpty: allowEmpty) {
        return [.init(instanceID: 1, mask: hybrid)]
      }
      return []
    }

    let request = Request()
    let worker = Task.detached(priority: .userInitiated) {
      try Task.checkCancellation()
      let handler = VNImageRequestHandler(cgImage: try RasterIO.displayImage(image), options: [:])
      do { try handler.perform([request.value]) } catch {
        try Task.checkCancellation()
        throw CraftError.unavailable("Apple's on-device subject model could not run: \(error.localizedDescription)")
      }
      try Task.checkCancellation()
      guard let observation = request.value.results?.first, !observation.allInstances.isEmpty else {
        if allowEmpty { return [DetectedObjectMask]() }
        throw CraftError.invalid("No foreground subject was found. Try an image with a distinct subject.")
      }
      let instances:IndexSet
      if let point {
        let label=try Self.instance(at:point,in:observation.instanceMask,imageWidth:image.width,imageHeight:image.height)
        guard label>0,observation.allInstances.contains(label) else {throw CraftError.invalid("No foreground object at this point. Choose a distinct object or paint its mask manually.")}
        instances=IndexSet(integer:label)
      } else if let region {
        instances = try Self.instances(overlapping: region, labels: observation.instanceMask,
          valid: observation.allInstances, allowEmpty: allowEmpty)
        if instances.isEmpty { return [DetectedObjectMask]() }
      } else {instances=observation.allInstances}
      if allObjects {try MaskAllObjectsEdit.checkBudget(width:image.width,height:image.height,count:instances.count)}
      let sets = allObjects ? instances.map { IndexSet(integer:$0) } : [instances]
      var result:[DetectedObjectMask]=[]
      for labels in sets {
        try Task.checkCancellation()
        let buffer=try observation.generateScaledMaskForImage(forInstances:labels,from:handler)
        result.append(.init(instanceID:labels.first!,mask:try Self.coverage(buffer,width:image.width,height:image.height)))
      }
      return result
    }
    return try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: {
      worker.cancel()
      request.value.cancel()
    })
  }

  /// Hybrid whole-image subject matting combining Apple Vision Instance + Person Segmentation,
  /// native-resolution Uniform-Backdrop Matting (with Vision-protected counter punch-out),
  /// and local MIT BiRefNet-Lite CoreML inference.
  private func detectHybridForeground(_ image: Surface, allowEmpty: Bool) async throws -> SelectionMask? {
    let width = image.width, height = image.height
    let pixelCount = width * height
    let rgbaData = try image.rgbaData(depth: .u8)
    let rgbaBytes = [UInt8](rgbaData)
    let mode = ForegroundProcessingMode.current

    // Step 1: Run Apple Vision Instance + Person Segmentation on a white-flattened CGImage
    // so transparent PNGs never feed garbage premultiplied RGB into Vision.
    let instRequest = Request()
    let personRequest = VNGeneratePersonSegmentationRequest()
    personRequest.qualityLevel = .accurate
    personRequest.outputPixelFormat = kCVPixelFormatType_OneComponent8

    let visionWorker = Task.detached(priority: .userInitiated) { () throws -> (instance: [Float], person: [Float], hasVisionInstance: Bool) in
      try Task.checkCancellation()
      let flattened = try Self.makeWhiteFlattenedCGImage(rgbaBytes: rgbaBytes, width: width, height: height)
      let handler = VNImageRequestHandler(cgImage: flattened, options: [:])
      try? handler.perform([instRequest.value, personRequest])
      try Task.checkCancellation()

      var instMask = [Float](repeating: 0, count: pixelCount)
      var hasVisionInstance = false
      if let obs = instRequest.value.results?.first, !obs.allInstances.isEmpty,
         let buffer = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler),
         CVPixelBufferGetWidth(buffer) == width,
         CVPixelBufferGetHeight(buffer) == height,
         CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float,
         CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess {
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        if let base = CVPixelBufferGetBaseAddress(buffer) {
          let stride = CVPixelBufferGetBytesPerRow(buffer)
          for y in 0..<height {
            let row = base.advanced(by: y * stride).assumingMemoryBound(to: Float.self)
            let dst = y * width
            for x in 0..<width {
              let v = row[x]
              instMask[dst + x] = v.isFinite ? min(1, max(0, v)) : 0
            }
          }
          hasVisionInstance = true
        }
      }

      var persMask = [Float](repeating: 0, count: pixelCount)
      if let obs = personRequest.results?.first {
        let buf = obs.pixelBuffer
        let bw = CVPixelBufferGetWidth(buf), bh = CVPixelBufferGetHeight(buf)
        if bw > 0, bh > 0, CVPixelBufferLockBaseAddress(buf, .readOnly) == kCVReturnSuccess {
          defer { CVPixelBufferUnlockBaseAddress(buf, .readOnly) }
          if let base = CVPixelBufferGetBaseAddress(buf) {
            let stride = CVPixelBufferGetBytesPerRow(buf)
            let ptr = base.assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
              let sy = min(bh - 1, (y * bh) / height)
              let dst = y * width
              let srcRow = sy * stride
              for x in 0..<width {
                let sx = min(bw - 1, (x * bw) / width)
                persMask[dst + x] = Float(ptr[srcRow + sx]) * (1.0 / 255.0)
              }
            }
          }
        }
      }
      return (instMask, persMask, hasVisionInstance)
    }

    let vision = try await withTaskCancellationHandler(operation: { try await visionWorker.value }, onCancel: {
      visionWorker.cancel()
      instRequest.value.cancel()
    })

    // Step 2: Analyze border transparency and uniform-backdrop profile
    let border = Self.analyzeBorder(rgbaBytes: rgbaBytes, width: width, height: height)
    var personPixels = 0
    for v in vision.person where v > 0.5 { personPixels += 1 }
    let personCoverage = Float(personPixels) / Float(max(1, pixelCount))

    // Route A: Clean uniform backdrop (logos, typography, graphics, illustrations, studio flat lays)
    // when no full-frame human portrait is present. Produces pixel-exact native-resolution cutouts
    // with soft anti-aliased fringes and Vision-protected interior counter punch-out.
    if border.isUniformBackdrop && border.transparentFraction < 0.40 && personCoverage < 0.05 {
      if let backdropMask = Self.uniformBackdropMatte(
        rgbaBytes: rgbaBytes,
        width: width,
        height: height,
        bgColor: border.backdropColor,
        visionInstance: vision.instance
      ) {
        return try Self.selectionMask(from: backdropMask, width: width, height: height)
      }
    }

    // Route B: Complex photos, portraits, fine hair, landscapes, or pre-transparent illustrations.
    // Use local MIT BiRefNet-Lite CoreML (~0.75s) when installed and enabled.
    let useCoreML = mode != .deviceFast && CoreMLBackgroundMatting.isModelInstalled
    if useCoreML, let biref = try? await CoreMLBackgroundMatting.shared.matte(rgba8: rgbaBytes, width: width, height: height) {
      var fused = biref
      if personCoverage >= 0.02 {
        for i in 0..<pixelCount {
          if vision.person[i] > 0.72 && fused[i] < 0.45 {
            fused[i] = max(fused[i], vision.person[i] * 0.85)
          }
        }
      }
      if let mask = try Self.nonEmptySelectionMask(from: fused, width: width, height: height) {
        return mask
      }
    }

    // Route C: Zero-download Apple Vision fusion fallback (Instance + Person + Existing Alpha guard).
    var fused = [Float](repeating: 0, count: pixelCount)
    if border.transparentFraction >= 0.40 {
      // Preserve existing watercolor / soft-alpha strokes cleanly when no BiRefNet model is installed.
      for i in 0..<pixelCount {
        let origA = Float(rgbaBytes[i * 4 + 3]) * (1.0 / 255.0)
        let vis = max(vision.instance[i], vision.person[i])
        fused[i] = origA > 0.02 ? max(vis, origA) : 0
      }
    } else if vision.hasVisionInstance || personCoverage >= 0.005 {
      for i in 0..<pixelCount {
        fused[i] = max(vision.instance[i], vision.person[i])
      }
    }

    if let mask = try Self.nonEmptySelectionMask(from: fused, width: width, height: height) {
      return mask
    }
    if allowEmpty { return nil }
    throw CraftError.invalid("No foreground subject was found. Try an image with a distinct subject.")
  }

  private struct BorderAnalysis {
    let transparentFraction: Float
    let isUniformBackdrop: Bool
    let backdropColor: (Float, Float, Float)
  }

  private static func analyzeBorder(rgbaBytes: [UInt8], width: Int, height: Int) -> BorderAnalysis {
    let band = min(3, max(1, min(width, height) / 4))
    var borderR: [Float] = []
    var borderG: [Float] = []
    var borderB: [Float] = []
    borderR.reserveCapacity((width + height) * band * 2)
    borderG.reserveCapacity((width + height) * band * 2)
    borderB.reserveCapacity((width + height) * band * 2)
    var transparentBorder = 0
    var totalBorder = 0

    for y in 0..<height {
      let yOnEdge = y < band || y >= height - band
      for x in 0..<width {
        if !yOnEdge && x >= band && x < width - band { continue }
        totalBorder += 1
        let i = (y * width + x) * 4
        let a = Float(rgbaBytes[i + 3]) * (1.0 / 255.0)
        if a < 0.15 {
          transparentBorder += 1
          continue
        }
        let inv = 1.0 - a
        borderR.append(Float(rgbaBytes[i]) * a + 255.0 * inv)
        borderG.append(Float(rgbaBytes[i + 1]) * a + 255.0 * inv)
        borderB.append(Float(rgbaBytes[i + 2]) * a + 255.0 * inv)
      }
    }

    let transFrac = Float(transparentBorder) / Float(max(1, totalBorder))
    guard !borderR.isEmpty else {
      return BorderAnalysis(transparentFraction: transFrac, isUniformBackdrop: false, backdropColor: (255, 255, 255))
    }

    let sr = borderR.sorted(), sg = borderG.sorted(), sb = borderB.sorted()
    let mid = sr.count / 2
    let bg = (sr[mid], sg[mid], sb[mid])

    var matchDists: [Float] = []
    matchDists.reserveCapacity(borderR.count)
    for k in 0..<borderR.count {
      let dr = borderR[k] - bg.0, dg = borderG[k] - bg.1, db = borderB[k] - bg.2
      let d = sqrt(dr * dr + dg * dg + db * db)
      if d <= 24.0 { matchDists.append(d) }
    }
    let matchFrac = Float(matchDists.count) / Float(borderR.count)
    matchDists.sort()
    let medianDist = matchDists.isEmpty ? 999.0 : matchDists[matchDists.count / 2]
    let uniform = matchFrac >= 0.70 && medianDist <= 10.0
    return BorderAnalysis(transparentFraction: transFrac, isUniformBackdrop: uniform, backdropColor: bg)
  }

  /// Native-resolution Uniform-Backdrop Matting with Vision-Protected Interior Counter Punch-Out
  /// and 2px linear alpha fringe estimation.
  package static func uniformBackdropMatte(
    rgbaBytes: [UInt8],
    width: Int,
    height: Int,
    bgColor bg: (Float, Float, Float),
    visionInstance: [Float]
  ) -> [Float]? {
    let n = width * height
    guard n > 0, rgbaBytes.count >= n * 4, visionInstance.count == n else { return nil }

    var rgb = [(Float, Float, Float)](repeating: (255, 255, 255), count: n)
    var dists = [Float](repeating: 0, count: n)
    for i in 0..<n {
      let p = i * 4
      let a = Float(rgbaBytes[p + 3]) * (1.0 / 255.0)
      let inv = 1.0 - a
      let r = Float(rgbaBytes[p]) * a + 255.0 * inv
      let g = Float(rgbaBytes[p + 1]) * a + 255.0 * inv
      let b = Float(rgbaBytes[p + 2]) * a + 255.0 * inv
      rgb[i] = (r, g, b)
      let dr = r - bg.0, dg = g - bg.1, db = b - bg.2
      dists[i] = sqrt(dr * dr + dg * dg + db * db)
    }

    // 1. Border-seeded outer backdrop flood-fill (protects off-white interior of Vision subjects)
    var isBg = [Bool](repeating: false, count: n)
    var queue = [Int]()
    queue.reserveCapacity(n / 2)
    for x in 0..<width {
      let top = x
      if dists[top] <= 20.0 { isBg[top] = true; queue.append(top) }
      if height > 1 {
        let bot = (height - 1) * width + x
        if !isBg[bot] && dists[bot] <= 20.0 { isBg[bot] = true; queue.append(bot) }
      }
    }
    for y in 1..<max(1, height - 1) {
      let left = y * width
      if !isBg[left] && dists[left] <= 20.0 { isBg[left] = true; queue.append(left) }
      if width > 1 {
        let right = left + width - 1
        if !isBg[right] && dists[right] <= 20.0 { isBg[right] = true; queue.append(right) }
      }
    }

    var head = 0
    while head < queue.count {
      let cur = queue[head]; head += 1
      let cx = cur % width, cy = cur / width
      if cx > 0 {
        let ni = cur - 1
        if !isBg[ni] && (dists[ni] <= 10.0 || (dists[ni] <= 18.0 && visionInstance[ni] < 0.75)) {
          isBg[ni] = true; queue.append(ni)
        }
      }
      if cx + 1 < width {
        let ni = cur + 1
        if !isBg[ni] && (dists[ni] <= 10.0 || (dists[ni] <= 18.0 && visionInstance[ni] < 0.75)) {
          isBg[ni] = true; queue.append(ni)
        }
      }
      if cy > 0 {
        let ni = cur - width
        if !isBg[ni] && (dists[ni] <= 10.0 || (dists[ni] <= 18.0 && visionInstance[ni] < 0.75)) {
          isBg[ni] = true; queue.append(ni)
        }
      }
      if cy + 1 < height {
        let ni = cur + width
        if !isBg[ni] && (dists[ni] <= 10.0 || (dists[ni] <= 18.0 && visionInstance[ni] < 0.75)) {
          isBg[ni] = true; queue.append(ni)
        }
      }
    }

    // 2. Vision-protected interior counter punch-out (removes letter holes like B, g, A, o
    //    while preserving white eyes, teeth, and highlights inside detected subjects).
    var visited = [Bool](repeating: false, count: n)
    var comp = [Int]()
    for i in 0..<n {
      if isBg[i] || visited[i] || dists[i] > 14.0 { continue }
      comp.removeAll(keepingCapacity: true)
      comp.append(i)
      visited[i] = true
      var ch = 0
      var sumVis: Float = 0
      var pureCount = 0
      while ch < comp.count {
        let cur = comp[ch]; ch += 1
        sumVis += visionInstance[cur]
        if dists[cur] <= 8.0 { pureCount += 1 }
        let cx = cur % width, cy = cur / width
        if cx > 0 {
          let ni = cur - 1
          if !isBg[ni] && !visited[ni] && dists[ni] <= 14.0 { visited[ni] = true; comp.append(ni) }
        }
        if cx + 1 < width {
          let ni = cur + 1
          if !isBg[ni] && !visited[ni] && dists[ni] <= 14.0 { visited[ni] = true; comp.append(ni) }
        }
        if cy > 0 {
          let ni = cur - width
          if !isBg[ni] && !visited[ni] && dists[ni] <= 14.0 { visited[ni] = true; comp.append(ni) }
        }
        if cy + 1 < height {
          let ni = cur + width
          if !isBg[ni] && !visited[ni] && dists[ni] <= 14.0 { visited[ni] = true; comp.append(ni) }
        }
      }
      if comp.count >= 24 && comp.count < n / 2 {
        let meanVis = sumVis / Float(comp.count)
        let pureFrac = Float(pureCount) / Float(comp.count)
        if meanVis < 0.45 && pureFrac >= 0.35 {
          for px in comp { isBg[px] = true }
        }
      }
    }

    // Check foreground fraction; bail out cleanly to neural fallback on solid/degenerate images.
    var fgCount = 0
    for i in 0..<n where !isBg[i] { fgCount += 1 }
    if fgCount == 0 || Float(fgCount) / Float(n) < 0.001 || Float(fgCount) / Float(n) > 0.998 {
      return nil
    }

    // 3. Soft linear anti-aliased fringe alpha along the 2px boundary adjacent to background
    var mask = [Float](repeating: 1.0, count: n)
    for i in 0..<n where isBg[i] { mask[i] = 0.0 }
    var isFringe = [Bool](repeating: false, count: n)
    for y in 0..<height {
      let y0 = max(0, y - 2), y1 = min(height - 1, y + 2)
      for x in 0..<width {
        let i = y * width + x
        if isBg[i] || dists[i] >= 120.0 { continue }
        let x0 = max(0, x - 2), x1 = min(width - 1, x + 2)
        var adjBg = false
        outer: for ny in y0...y1 {
          let row = ny * width
          for nx in x0...x1 {
            if isBg[row + nx] { adjBg = true; break outer }
          }
        }
        if adjBg { isFringe[i] = true }
      }
    }

    for y in 0..<height {
      let y0 = max(0, y - 3), y1 = min(height - 1, y + 3)
      for x in 0..<width {
        let i = y * width + x
        guard isFringe[i] else { continue }
        let x0 = max(0, x - 3), x1 = min(width - 1, x + 3)
        var fr: Float = 0, fg: Float = 0, fb: Float = 0, fw: Float = 0
        for ny in y0...y1 {
          let row = ny * width
          for nx in x0...x1 {
            let ni = row + nx
            if !isBg[ni] && !isFringe[ni] && dists[ni] > 30.0 {
              fr += rgb[ni].0; fg += rgb[ni].1; fb += rgb[ni].2; fw += 1
            }
          }
        }
        if fw > 0 {
          let vx = fr / fw - bg.0, vy = fg / fw - bg.1, vz = fb / fw - bg.2
          let denom = vx * vx + vy * vy + vz * vz
          if denom > 400.0 {
            let px = rgb[i].0 - bg.0, py = rgb[i].1 - bg.1, pz = rgb[i].2 - bg.2
            mask[i] = min(1.0, max(0.0, (px * vx + py * vy + pz * vz) / denom))
          }
        }
      }
    }
    return mask
  }

  private static func makeWhiteFlattenedCGImage(rgbaBytes: [UInt8], width: Int, height: Int) throws -> CGImage {
    let n = width * height
    var flat = [UInt8](repeating: 255, count: n * 4)
    for i in 0..<n {
      let p = i * 4
      let a = Float(rgbaBytes[p + 3]) * (1.0 / 255.0)
      let inv = 255.0 * (1.0 - a)
      flat[p] = UInt8(min(255, max(0, Int((Float(rgbaBytes[p]) * a + inv).rounded()))))
      flat[p + 1] = UInt8(min(255, max(0, Int((Float(rgbaBytes[p + 1]) * a + inv).rounded()))))
      flat[p + 2] = UInt8(min(255, max(0, Int((Float(rgbaBytes[p + 2]) * a + inv).rounded()))))
      flat[p + 3] = 255
    }
    guard let provider = CGDataProvider(data: Data(flat) as CFData),
          let cg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
          ) else {
      throw CraftError.unavailable("Could not prepare image for subject detection.")
    }
    return cg
  }

  private static func selectionMask(from floats: [Float], width: Int, height: Int) throws -> SelectionMask {
    var bytes = [UInt8](repeating: 0, count: width * height)
    for i in 0..<bytes.count {
      let v = floats[i]
      bytes[i] = v.isFinite ? UInt8((min(1, max(0, v)) * 255).rounded()) : 0
    }
    return try SelectionMask(width: width, height: height, bytes: bytes)
  }

  private static func nonEmptySelectionMask(from floats: [Float], width: Int, height: Int) throws -> SelectionMask? {
    let mask = try selectionMask(from: floats, width: width, height: height)
    return mask.bounds == nil ? nil : mask
  }
  package static func instances(overlapping region: SelectionMask, labels: CVPixelBuffer,
    valid: IndexSet, allowEmpty: Bool = false) throws -> IndexSet {
    let width = CVPixelBufferGetWidth(labels), height = CVPixelBufferGetHeight(labels)
    guard width > 0, height > 0, CVPixelBufferGetPixelFormatType(labels) == kCVPixelFormatType_OneComponent8,
      CVPixelBufferLockBaseAddress(labels, .readOnly) == kCVReturnSuccess else {
      throw CraftError.invalid("Unsupported object label map.")
    }
    defer { CVPixelBufferUnlockBaseAddress(labels, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(labels) else { throw CraftError.invalid("Empty object label map.") }
    let stride = CVPixelBufferGetBytesPerRow(labels)
    let data = base.assumingMemoryBound(to: UInt8.self)
    var area = [Int](repeating: 0, count: 256)
    var hits = area
    var guideArea = 0
    for y in 0..<height {
      try Task.checkCancellation()
      let sy = min(region.height - 1, (2 * y + 1) * region.height / (2 * height))
      for x in 0..<width {
        let label = Int(data[y * stride + x])
        area[label] += 1
        let sx = min(region.width - 1, (2 * x + 1) * region.width / (2 * width))
        if region.byte(at: sy * region.width + sx) >= 128 {
          hits[label] += 1
          guideArea += 1
        }
      }
    }
    // A large guide may encompass several objects. A small guide can identify
    // an object by covering its interior even when it covers little of the instance.
    let selected = IndexSet(valid.filter {
      (1...255).contains($0) && hits[$0] > 0 && hits[$0] * 8 >= min(area[$0], guideArea)
    })
    guard allowEmpty || !selected.isEmpty else { throw CraftError.invalid("No object overlaps the selection guide.") }
    return selected
  }

  static func coverage(_ buffer:CVPixelBuffer,width:Int,height:Int)throws->SelectionMask {
      guard CVPixelBufferGetWidth(buffer) == width,
        CVPixelBufferGetHeight(buffer) == height,
        CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float,
        CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess
      else { throw CraftError.unavailable("Apple Vision returned an unsupported foreground mask.") }
      defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
      guard let base = CVPixelBufferGetBaseAddress(buffer) else {
        throw CraftError.unavailable("Apple Vision returned an empty mask buffer.")
      }
      let stride = CVPixelBufferGetBytesPerRow(buffer)
      var bytes = [UInt8](repeating: 0, count: width * height)
      for y in 0..<height {
        try Task.checkCancellation()
        let row = base.advanced(by: y * stride).assumingMemoryBound(to: Float.self)
        for x in 0..<width {
          let value = row[x]
          guard value.isFinite else { throw CraftError.invalid("Invalid foreground mask sample.") }
          bytes[y * width + x] = UInt8((min(1, max(0, value)) * 255).rounded())
        }
      }
      return try SelectionMask(width: width, height: height, bytes: bytes)
  }
  public static func instance(at point:PathPoint,in buffer:CVPixelBuffer,imageWidth:Int,imageHeight:Int)throws->Int {
    let w=CVPixelBufferGetWidth(buffer),h=CVPixelBufferGetHeight(buffer)
    guard imageWidth>0,imageHeight>0,w>0,h>0,point.x.isFinite,point.y.isFinite,point.x>=0,point.y>=0,point.x<Double(imageWidth),point.y<Double(imageHeight),CVPixelBufferGetPixelFormatType(buffer)==kCVPixelFormatType_OneComponent8,CVPixelBufferLockBaseAddress(buffer,.readOnly)==kCVReturnSuccess else {throw CraftError.invalid("Unsupported object label mask or point.")}
    defer {CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
    guard let base=CVPixelBufferGetBaseAddress(buffer) else {throw CraftError.invalid("Empty object label mask.")}
    // Document coordinates and Vision pixel-buffer rows both start at the top left.
    let x=min(w-1,Int(point.x/Double(imageWidth)*Double(w))),y=min(h-1,Int(point.y/Double(imageHeight)*Double(h)))
    return Int(base.assumingMemoryBound(to:UInt8.self)[y*CVPixelBufferGetBytesPerRow(buffer)+x])
  }
}

public enum ForegroundSelection {
  public static let maximumPixels = 8_388_608
  public static func checkSize(_ width: Int, _ height: Int) throws {
    guard width > 0, height > 0, width <= 6000, height <= 6000,
      width <= maximumPixels / height else {
      throw CraftError.unsupported("Subject detection supports up to 6000 pixels per side and 8,388,608 canvas pixels.")
    }
  }
  public static func command(document: CraftDocument, layerID: UUID, removeBackground: Bool,
    sampleAllLayers: Bool = false, mode: SelectionMode = .replace,
    detector: any ForegroundDetecting = VisionForegroundDetector()) async throws -> Command {
    try checkSize(document.width, document.height)
    guard let layer = document.layers.first(where: { $0.id == layerID }),
      case .raster = layer.content else {
      throw CraftError.invalid("Select a pixel layer for automatic subject detection.")
    }
    if removeBackground {
      guard !document.isLocked(layerID), layer.mask == nil else {
        throw CraftError.invalid("Unlock the pixel layer and delete or apply its existing mask first.")
      }
    }
    let input: Surface
    if sampleAllLayers { input = try Renderer.composite(document) }
    else {
      var source = layer
      source.visible = true
      source.style = nil
      input = try Renderer.clippingCoverage(source, in: document)
    }
    let proxy = try ColorManagement.converted(input, from: document, to: CraftDocument(width: 1, height: 1))
    let mask = try await detector.mask(for: proxy)
    try Task.checkCancellation()
    return removeBackground ? .removeBackground(layerID, mask) : .selectSubject(mask, mode)
  }
}
