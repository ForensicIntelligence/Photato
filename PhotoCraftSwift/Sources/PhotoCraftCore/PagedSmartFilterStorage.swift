import Foundation

/// Storage changes only. Pixel math stays in SmartFilterEngine and RasterGeometry.
enum PagedSmartFilterStorage {
  static func placed(_ source: Surface, transform: Transform2D, bounds: IntRect) throws -> Surface {
    let integerPlacement = transform.a == 1 && transform.b == 0 && transform.c == 0 && transform.d == 1
      && transform.tx == transform.tx.rounded() && transform.ty == transform.ty.rounded()
      && abs(Double(bounds.x) - transform.tx) <= 1_000_000
      && abs(Double(bounds.y) - transform.ty) <= 1_000_000
    if integerPlacement {
      try Task.checkCancellation()
      // Integer centers use the same premultiplied bicubic sample with zero
      // off-center weights. Evaluate the stored sample and implicit color once
      // each where possible before reframing the exact placed pixels.
      let sampled = try source.mappedStoredSamples { pixel in
        RasterGeometry.sampleValues(width: 1, height: 1, x: 0.5, y: 0.5,
          method: .bicubic, clampEdges: true) { _, _ in pixel }.quantized(source.depth)
      }.quantizedStoredDepth(source.depth)
      return try sampled.reframedExactly(bounds: IntRect(x: bounds.x - Int(transform.tx),
        y: bounds.y - Int(transform.ty), width: bounds.width, height: bounds.height), fill: .clear)
    }
    return try RasterGeometry.render(source, transform: transform, bounds: bounds, method: .bicubic, clampEdges: true)
  }
  static func read(_ s:Surface,_ x:Int,_ y:Int)->Pixel {
    s.depth == .f32 ? s.linearPixel(x:x,y:y):s.pixel(x:x,y:y)
  }
  static func combine(_ a:Surface,_ b:Surface,pointwise:Bool,extraSources:[Surface]=[],
    affectedRegions: [IntRect] = [], useStoredSamples: Bool = false, implicitOperation: ((Pixel, Pixel) -> Pixel)? = nil,
    preparePatch: ((IntRect) throws -> ((Pixel, Pixel, Int, Int) -> Pixel))? = nil,
    operation: @escaping (Pixel, Pixel, Int, Int) -> Pixel) throws -> Surface {
    try Task.checkCancellation()
    let implicitA=try a.reframedImplicitValue(width:1,height:1)
    let implicitB=try b.reframedImplicitValue(width:1,height:1)
    // The legacy combiner chooses one working domain from the base layer,
    // including when a derived filter result has a different storage depth.
    let linear = useStoredSamples ? a.colorEncoding == .linearRGB : a.depth == .f32
    func working(_ s: Surface, _ x: Int, _ y: Int) -> Pixel {
      linear ? s.linearPixel(x: x, y: y) : s.pixel(x: x, y: y)
    }
    let value=implicitOperation?(working(implicitA,0,0),working(implicitB,0,0))
      ?? operation(working(implicitA,0,0),working(implicitB,0,0),0,0)
    // Visit the full grid only when no default coverage is established.
    let defaultResult = pointwise ? value : .clear
    let template=try a.reframedImplicitValue(width:a.width,height:a.height,
      sample:defaultResult,linear:linear)
    let builder=try Surface.PagedBuilder(template:template)
    func append(_ rect:IntRect)throws {
      let sample = try preparePatch?(rect) ?? operation
      var patch=try template.reframedImplicitValue(width:rect.width,height:rect.height)
      for y in 0..<rect.height {try Task.checkCancellation();for x in 0..<rect.width {
        let px=rect.x+x,py=rect.y+y,p=sample(working(a,px,py),working(b,px,py),px,py)
        if p.hasSameBits(as: defaultResult) { continue }
        if linear {patch.setLinearPixel(x:x,y:y,p)}else{patch.setPixel(x:x,y:y,p)}
      }}
      try builder.append(patch,atX:rect.x,atY:rect.y)
    }
    if pointwise {
      for rect in patchRegions(width: a.width, height: a.height,
        tileKeys: ([a, b] + extraSources).map(\.storedTileKeys), rectangles: affectedRegions) {
        try Task.checkCancellation()
        try append(rect)
      }
    }else{
      for y in stride(from:0,to:a.height,by:64){for x in stride(from:0,to:a.width,by:2048){
        try append(IntRect(x:x,y:y,width:min(2048,a.width-x),height:min(64,a.height-y)))
      }}
    }
    return try builder.finish()
  }
  /// Merge ascending tile streams into bounded, aligned row patches.
  static func patchRegions(width: Int, height: Int, tileKeys: [AnySequence<Int>],
    rectangles: [IntRect]) -> AnySequence<IntRect> {
    let side = Surface.tileSide, columns = (width + side - 1) / side
    var sources = tileKeys
    if !rectangles.isEmpty {
      let patches = GeometryPatchRegions(width: width, height: height, rectangles: rectangles)
      sources.append(AnySequence(patches.lazy.flatMap { rect -> Range<Int> in
        let start = rect.y / side * columns + rect.x / side
        return start..<(start + (rect.width + side - 1) / side)
      }))
    }
    return AnySequence {
      let keys = TileKeys(sources: sources).makeIterator()
      var next = keys.next()
      return AnyIterator<IntRect> {
        guard let first = next else { return nil }
        let row = first / columns
        var end = first + 1
        next = keys.next()
        while let key = next, key == end, key / columns == row, end - first < 32 {
          end += 1
          next = keys.next()
        }
        let x = first % columns * side, y = row * side
        return IntRect(x: x, y: y, width: min(width - x, (end - first) * side), height: min(side, height - y))
      }
    }
  }
  private struct TileKeys:Sequence {
    let sources: [AnySequence<Int>]
    func makeIterator()->AnyIterator<Int>{
      var iterators = sources.map { $0.makeIterator() }
      var heads=iterators.indices.map{iterators[$0].next()}
      return AnyIterator {
        guard let key=heads.compactMap({$0}).min() else{return nil}
        for i in heads.indices where heads[i]==key{heads[i]=iterators[i].next()}
        return key
      }
    }
  }
}
