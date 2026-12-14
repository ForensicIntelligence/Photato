import Foundation

public struct SelectionModification:Codable,Equatable,Sendable {
  public enum Kind:String,Codable,CaseIterable,Sendable {
    case border,smooth,expand,contract
    public var title:String {switch self {case .border:"Border";case .smooth:"Smooth";case .expand:"Expand";case .contract:"Contract"}}
    public var maximum:Int {self == .border ? 200:100}
  }
  public var operation:Kind
  public var amount:Int
  public var atCanvasBounds:Bool
  public init(_ operation:Kind,amount:Int=1,atCanvasBounds:Bool=false){self.operation=operation;self.amount=amount;self.atCanvasBounds=atCanvasBounds}
  public func validate()throws {guard (1...operation.maximum).contains(amount) else {throw CraftError.invalid("\(operation.title) requires1–\(operation.maximum) pixels.")}}
  public func command(in document:CraftDocument)throws->Command {
    try validate();guard let mask=try document.coverageSelection() else {throw CraftError.invalid("Make a pixel selection first.")}
    return .modifiedSelection(try applied(to:mask),operation)
  }
  public func applied(to mask:SelectionMask)throws->SelectionMask {
    try validate();let source=try mask.coverageSurface()
    if operation == .border {
      if PhotoshopCalibrationRuntime.isCalibrated {
        return try Self.calibratedPhotoshopBorder(source, amount: amount, edge: atCanvasBounds)
      }
      let lower=amount/2,upper=(amount+1)/2
      func band(_ radius:Int)throws->Surface {
        let outside=try Self.filter(source,radius:radius,rank:.maximum,edge:atCanvasBounds)
        let inside=try Self.filter(source,radius:radius,rank:.minimum,edge:atCanvasBounds)
        return try outside.combiningStoredSamples(with:inside){a,b in
          let value=Float(max(0,Int((a.r*255).rounded())-Int((b.r*255).rounded())))
          return Pixel(value,value,value)
        }
      }
      let a=try band(lower),b=upper==lower ? a:try band(upper)
      // Round the symmetric half-width result in integer coverage units, avoiding
      // cancellation around half-byte ties in normalized floating-point masks.
      return try SelectionMask(coverage:a.combiningStoredSamples(with:b){x,y in
        let value=Float((Int(x.r)+Int(y.r)+1)/2)/255
        return Pixel(value,value,value)
      })
    }
    let rank:Rank=operation == .expand ? .maximum:operation == .contract ? .minimum:.median
    return try SelectionMask(coverage:Self.filter(source,radius:amount,rank:rank,edge:atCanvasBounds))
  }
  static func strokeExtremum(_ source:Surface,radius:Int,maximum:Bool)throws->Surface{guard (0...250).contains(radius) else{throw CraftError.invalid("Stroke radius exceeds the current250-pixel working limit.")};return try filter(source,radius:radius,rank:maximum ? .maximum:.minimum,edge:true,strokeDisc:true)}
  private enum Rank {case minimum,maximum,median}
  /// A disc histogram slides horizontally inside a bounded tile halo. GRAY8 ranks
  /// retain soft coverage; median is majority voting for binary selections.
  private static func filter(_ source:Surface,radius:Int,rank:Rank,edge:Bool,strokeDisc:Bool=false)throws->Surface {
    try Task.checkCancellation();if radius==0{return source}
    let w=source.width,h=source.height,canvas=IntRect(x:0,y:0,width:w,height:h)
    let implicit=UInt8((unit(source.defaultPixel.r)*255).rounded()),v=Float(implicit)/255
    if source.tileCount==0 && (!edge || implicit==0 || rank == .maximum) {return source}
    var regions=source.tileCount*4096>w*h/4 ? [canvas]:try source.projectedGeometrySupport(.identity,bounds:canvas,halo:radius)
    if edge && implicit>0 {
      regions += [IntRect(x:0,y:0,width:w,height:min(h,radius)),IntRect(x:0,y:max(0,h-radius),width:w,height:min(h,radius)),IntRect(x:0,y:0,width:min(w,radius),height:h),IntRect(x:max(0,w-radius),y:0,width:min(w,radius),height:h)]
    }
    let builder=try Surface.PagedBuilder(width:w,height:h,depth:.u8,fill:Pixel(v,v,v))
    let calibratedDisc = PhotoshopCalibrationRuntime.isCalibrated && rank != .median
    let discR2 = calibratedDisc ? (Double(radius) + 0.5) * (Double(radius) + 0.5) : Double(radius * radius)
    let spans: [(Int, Int)] = (-radius...radius).map { dy in
      if strokeDisc && calibratedDisc {
        // Photoshop Selection Stroke measures Euclidean distance from selection boundary
        // (max(0, |dx|-0.5))^2 + (max(0, |dy|-0.5))^2 <= radius^2.
        let ey = max(0.0, Double(abs(dy)) - 0.5)
        let rem = Double(radius * radius) - ey * ey
        let half = rem >= 0 ? min(radius, Int(floor(sqrt(rem) + 0.5))) : 0
        return (dy, half)
      }
      return (dy, min(radius, Int(floor(sqrt(max(0.0, discR2 - Double(dy * dy)))))))
    }
    let population=spans.reduce(0){$0+2*$1.1+1},target=rank == .minimum ? 0:rank == .maximum ? population-1:population/2
    for region in GeometryPatchRegions(width:w,height:h,rectangles:regions) {
      let pw=region.width+2*radius,ph=region.height+2*radius
      var input=[UInt8](repeating:0,count:pw*ph)
      for y in 0..<ph {try Task.checkCancellation();let sy=region.y+y-radius
        for x in 0..<pw {let sx=region.x+x-radius
          if edge && (sx<0 || sy<0 || sx>=w || sy>=h) {continue}
          input[y*pw+x]=UInt8((unit(source.pixel(x:min(w-1,max(0,sx)),y:min(h-1,max(0,sy))).r)*255).rounded())
        }
      }
      var patch=try Surface(width:region.width,height:region.height,depth:.u8,fill:Pixel(v,v,v))
      for y in 0..<region.height {
        try Task.checkCancellation();var histogram=[Int](repeating:0,count:256)
        for (dy,half) in spans {let row=(y+radius+dy)*pw;for x in (radius-half)...(radius+half) {histogram[Int(input[row+x])]+=1}}
        var median=0,below=0
        while below+histogram[median]<=target {below+=histogram[median];median+=1}
        for x in 0..<region.width {
          if x>0 {
            for (dy,half) in spans {
              let row=(y+radius+dy)*pw,removed=Int(input[row+x-1+radius-half]),added=Int(input[row+x+radius+half])
              histogram[removed]-=1;histogram[added]+=1
              if removed<median {below-=1};if added<median {below+=1}
            }
            while below>target {median-=1;below-=histogram[median]}
            while below+histogram[median]<=target {below+=histogram[median];median+=1}
          }
          if median != Int(implicit) {let q=Float(median)/255;patch.setPixel(x:x,y:y,Pixel(q,q,q))}
        }
      }
      try builder.append(patch,atX:region.x,atY:region.y)
    }
    return try builder.finish()
  }

  /// Photoshop 27.2.0 calibrated Select > Modify > Border:
  /// 4-connected L1 distance outside and 8-connected L-infinity distance inside,
  /// with linear falloff `max(0, 255 - d * ceil(255 / amount))`.
  private static func calibratedPhotoshopBorder(_ source: Surface, amount: Int, edge: Bool) throws -> SelectionMask {
    let w = source.width, h = source.height
    var mask = [UInt8](repeating: 0, count: w * h)
    for y in 0..<h {
      for x in 0..<w {
        mask[y * w + x] = UInt8((unit(source.pixel(x: x, y: y).r) * 255).rounded())
      }
    }
    let inf = amount + 2
    var distOut = [Int](repeating: inf, count: w * h)
    var distIn = [Int](repeating: inf, count: w * h)
    var qOut = [Int](); qOut.reserveCapacity(w * h)
    var qIn = [Int](); qIn.reserveCapacity(w * h)
    for i in 0..<(w * h) {
      if mask[i] >= 128 {
        distOut[i] = 0; qOut.append(i)
        if edge {
          let x = i % w, y = i / w
          if x == 0 || y == 0 || x == w - 1 || y == h - 1 {
            distIn[i] = 1; qIn.append(i)
          }
        }
      } else {
        distIn[i] = 0; qIn.append(i)
      }
    }
    var head = 0
    while head < qOut.count {
      let cur = qOut[head]; head += 1
      let nd = distOut[cur] + 1
      if nd > amount { continue }
      let cx = cur % w, cy = cur / w
      if cx > 0, distOut[cur - 1] > nd { distOut[cur - 1] = nd; qOut.append(cur - 1) }
      if cx + 1 < w, distOut[cur + 1] > nd { distOut[cur + 1] = nd; qOut.append(cur + 1) }
      if cy > 0, distOut[cur - w] > nd { distOut[cur - w] = nd; qOut.append(cur - w) }
      if cy + 1 < h, distOut[cur + w] > nd { distOut[cur + w] = nd; qOut.append(cur + w) }
    }
    head = 0
    while head < qIn.count {
      let cur = qIn[head]; head += 1
      let nd = distIn[cur] + 1
      if nd > amount { continue }
      let cx = cur % w, cy = cur / w
      for dy in -1...1 {
        let ny = cy + dy
        guard ny >= 0, ny < h else { continue }
        for dx in -1...1 where dx != 0 || dy != 0 {
          let nx = cx + dx
          guard nx >= 0, nx < w else { continue }
          let ni = ny * w + nx
          if distIn[ni] > nd { distIn[ni] = nd; qIn.append(ni) }
        }
      }
    }
    let step = (255 + amount - 1) / amount
    var outBytes = [UInt8](repeating: 0, count: w * h)
    for i in 0..<(w * h) {
      let d = (mask[i] >= 128 ? distIn[i] : distOut[i]) - 1
      if d >= 0 && d < amount {
        outBytes[i] = UInt8(max(0, 255 - d * step))
      }
    }
    return try SelectionMask(width: w, height: h, bytes: outBytes)
  }
}
