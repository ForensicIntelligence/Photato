import Foundation

/// Native photo-finishing operations. Rust-derived denoising and Gaussian sharpening;
/// Lens/Motion are Photato deconvolution extensions, not Adobe algorithm equivalence.
public enum PhotoDetailEngine {
  public static func render(_ source:Surface,filter:RasterFilter,transform:Transform2D = .identity)throws->Surface {
    try filter.validate();guard filter.kind == .smartSharpen || filter.kind == .reduceNoise else { throw CraftError.invalid("Expected a photo detail filter.") }
    if filter.sharpen?.isIdentity == true || filter.denoise?.isIdentity == true { return source }
    try transform.validated()
    let w=source.width,h=source.height,n=w*h,linear=source.depth == .f32
    guard w<=RasterFilterEngine.maximumPixels/h else { throw CraftError.unsupported("Photo detail filters support layers up to8MP.") }
    var rgb=[[Float]](repeating:[Float](repeating:0,count:n),count:3),alpha=[Float](repeating:0,count:n)
    for y in 0..<h { try Task.checkCancellation();for x in 0..<w { let p=linear ? source.linearPixel(x:x,y:y):source.pixel(x:x,y:y);guard p.isFinite,max(abs(p.r),abs(p.g),abs(p.b))<=1e6 else { throw CraftError.invalid("Invalid photo detail input.") };let i=y*w+x;rgb[0][i]=p.r;rgb[1][i]=p.g;rgb[2][i]=p.b;alpha[i]=p.a } }
    if let settings=filter.sharpen { rgb=try sharpen(rgb,alpha,w,h,settings) }
    if let settings=filter.denoise { rgb=try denoise(rgb,w,h,settings,transform) }
    var result=source
    for y in 0..<h { try Task.checkCancellation();for x in 0..<w { let i=y*w+x;guard alpha[i]>0 else { continue };let p=Pixel(rgb[0][i],rgb[1][i],rgb[2][i],alpha[i]);guard p.isFinite else { throw CraftError.invalid("Nonfinite photo detail output.") };if linear { result.setLinearPixel(x:x,y:y,p) } else { result.setPixel(x:x,y:y,p) } } }
    return result
  }
  static func apply(_ filter:RasterFilter,source:Surface,layerID:UUID,index:Int,document:inout CraftDocument)throws {
    let matrix=document.layers[index].coordinateTransform
    let edited=try render(source,filter:filter,transform:matrix),protect=document.isTransparencyLocked(layerID),linear=document.depth == .f32
    var result=source
    for y in 0..<source.height { try Task.checkCancellation();for x in 0..<source.width { let q=matrix.point(Double(x)+0.5,Double(y)+0.5),coverage=document.selectionCoverage(x:Int(floor(q.x)),y:Int(floor(q.y)));if coverage<=0 { continue }
      let a=linear ? source.linearPixel(x:x,y:y):source.pixel(x:x,y:y);if protect && a.a==0 { continue };let b=linear ? edited.linearPixel(x:x,y:y):edited.pixel(x:x,y:y),value=coverage>=1 ? b:a.mixing(b,coverage:coverage)
      if linear { result.setLinearPixel(x:x,y:y,value) } else { result.setPixel(x:x,y:y,value) }
    } };document.layers[index].content = .raster(result)
  }
  static func sharpen(_ input:[[Float]],_ alpha:[Float],_ w:Int,_ h:Int,_ s:SmartSharpenSettings)throws->[[Float]] {
    var detail=input
    if s.remove == .gaussian {
      let a=try MattingFilters.gaussian(alpha,w,h,Float(s.radius))
      for c in 0..<3 { let premult=zip(input[c],alpha).map(*);let blurred=try MattingFilters.gaussian(premult,w,h,Float(s.radius));for i in alpha.indices { detail[c][i]=input[c][i]-(a[i]>1e-6 ? blurred[i]/a[i]:input[c][i]) } }
    } else {
      var planes=input.map{zip($0,alpha).map(*)};planes.append(alpha)
      let restored=try DetailDeconvolution.restore(planes,w,h,s)
      for c in 0..<3 { for i in alpha.indices { detail[c][i]=(restored[3][i]>1e-4 ? restored[c][i]/restored[3][i]:input[c][i])-input[c][i] } }
    }
    var weight=[Float](repeating:1,count:alpha.count)
    if s.shadows.fadeAmount>0 || s.highlights.fadeAmount>0 {
      let luma=alpha.indices.map{0.299*input[0][$0]+0.587*input[1][$0]+0.114*input[2][$0]}
      for (t,shadow) in [(s.shadows,true),(s.highlights,false)] where t.fadeAmount>0 {
        let smooth=try GalleryMath.blur(luma,w,h,1,Float(t.radius)),width=Float(t.tonalWidth/100),fade=Float(t.fadeAmount/100)
        for i in weight.indices { let tone=shadow ? smooth[i]:1-smooth[i];let mask=max(0,min(1,1-tone/width));weight[i] *= 1-fade*mask }
      }
    }
    var output=input;let amount=Float(s.amount/100),noise=Float(s.reduceNoise/100)
    for c in 0..<3 { try Task.checkCancellation();for i in alpha.indices { let d=detail[c][i],keep=1-noise*exp(-abs(d)*40);output[c][i] += amount*d*keep*weight[i] } }
    return output
  }
  static func box(_ input:[Float],_ w:Int,_ h:Int,_ channels:Int,_ radius:Int)throws->[Float] {
    try GalleryMath.line(GalleryMath.line(input,w,h,channels,(1,0),radius),w,h,channels,(0,1),radius)
  }
  static func guided(_ guide:[Float],_ plane:[Float],_ w:Int,_ h:Int,_ radius:Int,_ epsilon:Float)throws->[Float] {
    let n=guide.count;var m=[Float](repeating:0,count:n*4)
    for i in 0..<n { m[i*4]=guide[i];m[i*4+1]=plane[i];m[i*4+2]=guide[i]*guide[i];m[i*4+3]=guide[i]*plane[i] }
    m=try box(m,w,h,4,radius);var ab=[Float](repeating:0,count:n*2)
    for i in 0..<n { let g=m[i*4],p=m[i*4+1],variance=max(0,m[i*4+2]-g*g),a=(m[i*4+3]-g*p)/(variance+epsilon);ab[i*2]=a;ab[i*2+1]=p-a*g }
    ab=try box(ab,w,h,2,radius);return (0..<n).map{ab[$0*2]*guide[$0]+ab[$0*2+1]}
  }
  static func smooth(_ plane:[Float],_ w:Int,_ h:Int,_ strength:Double,_ preserve:Double)throws->[Float] {
    guard strength>0 else{return plane}
    let scaled = plane.map { Double($0) * 100.0 }
    let out = try rnPyramidDenoise(scaled, w, h, strength, preserve)
    return out.map { Float($0 / 100.0) }
  }

  // MARK: - Calibrated Photoshop 27.2.0 Reduce Noise (D50 CIE L*a*b*)
  @inline(__always) private static func rnSrgbToLin(_ c: Double) -> Double {
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
  }
  @inline(__always) private static func rnLinToSrgb(_ c: Double) -> Double {
    let v = min(max(c, 0.0), 1.0)
    return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1.0 / 2.4) - 0.055
  }
  @inline(__always) private static func rnLabF(_ t: Double) -> Double {
    t > (216.0 / 24389.0) ? cbrt(t) : (841.0 / 108.0) * t + (4.0 / 29.0)
  }
  @inline(__always) private static func rnLabFInv(_ f: Double) -> Double {
    f > (6.0 / 29.0) ? f * f * f : (108.0 / 841.0) * (f - 4.0 / 29.0)
  }
  @inline(__always) private static func rnSrgbToLabD50(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
    let rl = rnSrgbToLin(r), gl = rnSrgbToLin(g), bl = rnSrgbToLin(b)
    let x = 0.4360747 * rl + 0.3850649 * gl + 0.1430804 * bl
    let y = 0.2225045 * rl + 0.7168786 * gl + 0.0606169 * bl
    let z = 0.0139322 * rl + 0.0971045 * gl + 0.7141733 * bl
    let fx = rnLabF(x / 0.96422), fy = rnLabF(y), fz = rnLabF(z / 0.82521)
    return (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))
  }
  @inline(__always) private static func rnLabD50ToSrgb(_ l: Double, _ a: Double, _ b: Double) -> (Double, Double, Double) {
    let fy = (l + 16.0) / 116.0, fx = a / 500.0 + fy, fz = fy - b / 200.0
    let x = rnLabFInv(fx) * 0.96422, y = rnLabFInv(fy), z = rnLabFInv(fz) * 0.82521
    let rl =  3.1338561 * x - 1.6168667 * y - 0.4906146 * z
    let gl = -0.9787684 * x + 1.9161415 * y + 0.0334540 * z
    let bl =  0.0719453 * x - 0.2289914 * y + 1.4052427 * z
    return (rnLinToSrgb(rl), rnLinToSrgb(gl), rnLinToSrgb(bl))
  }
  private static func rnBox3(_ src: [Double], _ w: Int, _ h: Int) -> [Double] {
    var tmp = [Double](repeating: 0, count: w * h)
    for y in 0..<h {
      let base = y * w
      for x in 0..<w {
        let xm = max(0, x - 1), xp = min(w - 1, x + 1)
        tmp[base + x] = (src[base + xm] + src[base + x] + src[base + xp]) / 3.0
      }
    }
    var out = [Double](repeating: 0, count: w * h)
    for y in 0..<h {
      let ym = max(0, y - 1) * w, yc = y * w, yp = min(h - 1, y + 1) * w
      for x in 0..<w {
        out[yc + x] = (tmp[ym + x] + tmp[yc + x] + tmp[yp + x]) / 3.0
      }
    }
    return out
  }
  private static func rnDiffuseLevel(_ u0: [Double], _ w: Int, _ h: Int, _ kScale: Double, _ nIter: Int, _ alpha: Double) throws -> [Double] {
    guard nIter > 0, w > 0, h > 0 else { return u0 }
    let dt = 0.0545, n = w * h
    var gxx = [Double](repeating: 0, count: n), gxy = [Double](repeating: 0, count: n), gyy = [Double](repeating: 0, count: n)
    for y in 0..<h {
      let ym = max(0, y - 1) * w, yc = y * w, yp = min(h - 1, y + 1) * w
      for x in 0..<w {
        let xm = max(0, x - 1), xp = min(w - 1, x + 1)
        let gx = 0.5 * (u0[yc + xp] - u0[yc + xm]), gy = 0.5 * (u0[yp + x] - u0[ym + x])
        let i = yc + x; gxx[i] = gx * gx; gxy[i] = gx * gy; gyy[i] = gy * gy
      }
    }
    let jxx = rnBox3(gxx, w, h), jxy = rnBox3(gxy, w, h), jyy = rnBox3(gyy, w, h)
    let k2 = kScale * kScale
    var ac = [Double](repeating: 0, count: n), bc = [Double](repeating: 0, count: n), cc = [Double](repeating: 0, count: n)
    for i in 0..<n {
      let tr = jxx[i] + jyy[i]
      let sc = alpha > 0 ? 1.0 / (1.0 + alpha * tr) : 1.0
      let f = sc / (tr + k2)
      ac[i] = (jyy[i] + k2) * f; bc[i] = -jxy[i] * f; cc[i] = (jxx[i] + k2) * f
    }
    var u = u0, next = [Double](repeating: 0, count: n)
    for _ in 0..<nIter {
      try Task.checkCancellation()
      for y in 0..<h {
        let ym = max(0, y - 1) * w, yc = y * w, yp = min(h - 1, y + 1) * w
        for x in 0..<w {
          let xm = max(0, x - 1), xp = min(w - 1, x + 1)
          let uc = u[yc + x]
          let uxx = u[yc + xp] - 2.0 * uc + u[yc + xm]
          let uyy = u[yp + x] - 2.0 * uc + u[ym + x]
          let uxy = 0.25 * (u[yp + xp] - u[yp + xm] - u[ym + xp] + u[ym + xm])
          let i = yc + x
          next[i] = uc + dt * (ac[i] * uxx + 2.0 * bc[i] * uxy + cc[i] * uyy)
        }
      }
      swap(&u, &next)
    }
    return u
  }
  private static func rnDown2(_ u: [Double], _ w: Int, _ h: Int) -> ([Double], Int, Int) {
    let cw = max(1, w / 2), ch = max(1, h / 2)
    var out = [Double](repeating: 0, count: cw * ch)
    for y in 0..<ch {
      let y0 = min(h - 1, y * 2), y1 = min(h - 1, y * 2 + 1)
      for x in 0..<cw {
        let x0 = min(w - 1, x * 2), x1 = min(w - 1, x * 2 + 1)
        out[y * cw + x] = 0.25 * (u[y0 * w + x0] + u[y0 * w + x1] + u[y1 * w + x0] + u[y1 * w + x1])
      }
    }
    return (out, cw, ch)
  }
  private static func rnUp2(_ c: [Double], _ cw: Int, _ ch: Int, _ outW: Int, _ outH: Int) -> [Double] {
    var hx = [Double](repeating: 0, count: ch * outW)
    for y in 0..<ch {
      let base = y * cw
      for x in 0..<outW {
        let i = min(cw - 1, x / 2)
        let nbr = (x % 2 == 0) ? max(0, i - 1) : min(cw - 1, i + 1)
        hx[y * outW + x] = 0.75 * c[base + i] + 0.25 * c[base + nbr]
      }
    }
    var out = [Double](repeating: 0, count: outH * outW)
    for y in 0..<outH {
      let j = min(ch - 1, y / 2)
      let nbr = (y % 2 == 0) ? max(0, j - 1) : min(ch - 1, j + 1)
      let r0 = j * outW, r1 = nbr * outW, ro = y * outW
      for x in 0..<outW { out[ro + x] = 0.75 * hx[r0 + x] + 0.25 * hx[r1 + x] }
    }
    return out
  }
  private static func rnPreserveAlpha(_ strength: Double, _ preserve: Double) -> Double {
    let p = min(max(preserve, 0.0), 100.0)
    guard p > 0 else { return 0 }
    let pk  = [0.0, 10.0, 20.0, 30.0, 40.0, 50.0, 60.0, 70.0, 80.0, 90.0, 100.0]
    let a1  = [0.0, 0.055, 0.16, 0.29, 0.43, 0.57, 0.73, 0.90, 1.08, 1.28, 1.48]
    let a5  = [0.0, 0.065, 0.20, 0.37, 0.55, 0.75, 1.00, 1.30, 1.68, 2.22, 2.91]
    let a10 = [0.0, 0.085, 0.26, 0.50, 0.80, 1.13, 1.72, 2.48, 3.30, 4.15, 5.00]
    func interp(_ t: [Double]) -> Double {
      for i in 0..<10 where p <= pk[i + 1] {
        let u = (p - pk[i]) / (pk[i + 1] - pk[i])
        return t[i] + u * (t[i + 1] - t[i])
      }
      return t[10]
    }
    let s = min(max(strength, 1.0), 10.0)
    if s <= 5.0 { let u = (s - 1.0) / 4.0; return interp(a1) * (1 - u) + interp(a5) * u }
    let u = (s - 5.0) / 5.0; return interp(a5) * (1 - u) + interp(a10) * u
  }
  private static func rnPyramidDenoise(_ l: [Double], _ w: Int, _ h: Int, _ strength: Double, _ preserve: Double) throws -> [Double] {
    let sInt = min(max(Int(strength.rounded()), 0), 10)
    guard sInt > 0 else { return l }
    let schedule: [(Int, Int, Int)] = [
      (0,0,0),(0,0,4),(0,4,4),(0,4,8),(0,6,8),(0,8,8),
      (4,8,12),(8,8,12),(8,10,12),(10,10,12),(12,12,16)
    ]
    let (n2, n1, n0) = schedule[sInt]
    let alpha = rnPreserveAlpha(strength, preserve)
    if n2 > 0, w >= 4, h >= 4 {
      let (c1, w1, h1) = rnDown2(l, w, h)
      let (c2, w2, h2) = rnDown2(c1, w1, h1)
      let d2 = try rnDiffuseLevel(c2, w2, h2, 0.175, n2, alpha)
      let up1 = rnUp2(zip(d2, c2).map(-), w2, h2, w1, h1)
      let d1 = try rnDiffuseLevel(zip(c1, up1).map(+), w1, h1, 0.35, n1, alpha)
      let up0 = rnUp2(zip(d1, c1).map(-), w1, h1, w, h)
      return try rnDiffuseLevel(zip(l, up0).map(+), w, h, 0.70, n0, alpha)
    } else if n1 > 0, w >= 2, h >= 2 {
      let (c1, w1, h1) = rnDown2(l, w, h)
      let d1 = try rnDiffuseLevel(c1, w1, h1, 0.35, n1, alpha)
      let up0 = rnUp2(zip(d1, c1).map(-), w1, h1, w, h)
      return try rnDiffuseLevel(zip(l, up0).map(+), w, h, 0.70, n0, alpha)
    }
    return try rnDiffuseLevel(l, w, h, 0.70, n0, alpha)
  }
  private static func rnKCross(_ x: [Double], _ w: Int, _ h: Int) -> [Double] {
    var out = [Double](repeating: 0, count: w * h)
    for y in 0..<h {
      let ym = max(0, y - 1) * w, yc = y * w, yp = min(h - 1, y + 1) * w
      for x0 in 0..<w {
        let xm = max(0, x0 - 1), xp = min(w - 1, x0 + 1)
        out[yc + x0] = 0.25 * (x[ym + x0] + x[yp + x0] + x[yc + xm] + x[yc + xp])
      }
    }
    return out
  }
  private static func rnRemoveJpeg(_ l: [Double], _ w: Int, _ h: Int, _ matrix: Transform2D) -> [Double] {
    var r = [Double](repeating: 0, count: w * h)
    let p0 = matrix.point(0.5, 0.5)
    let ox = Int(floor(p0.x)), oy = Int(floor(p0.y))
    for x in 2..<(w - 1) {
      if ((x + ox) % 8 + 8) % 8 == 0 {
        for y in 0..<h {
          let row = y * w
          r[row + x - 1] += l[row + x - 2] - 2.0 * l[row + x - 1] + l[row + x]
          r[row + x]     += l[row + x - 1] - 2.0 * l[row + x]     + l[row + x + 1]
        }
      }
    }
    for y in 2..<(h - 1) {
      if ((y + oy) % 8 + 8) % 8 == 0 {
        for x in 0..<w {
          r[(y - 1) * w + x] += l[(y - 2) * w + x] - 2.0 * l[(y - 1) * w + x] + l[y * w + x]
          r[y * w + x]       += l[(y - 1) * w + x] - 2.0 * l[y * w + x]       + l[(y + 1) * w + x]
        }
      }
    }
    let kr = rnKCross(r, w, h), k2r = rnKCross(kr, w, h)
    return (0..<(w * h)).map { l[$0] + 0.25 * (r[$0] + kr[$0] + k2r[$0]) }
  }
  private static func rnLap4(_ x: [Double], _ w: Int, _ h: Int) -> [Double] {
    var out = [Double](repeating: 0, count: w * h)
    for y in 0..<h {
      let ym = max(0, y - 1) * w, yc = y * w, yp = min(h - 1, y + 1) * w
      for x0 in 0..<w {
        let xm = max(0, x0 - 1), xp = min(w - 1, x0 + 1)
        out[yc + x0] = 4.0 * x[yc + x0] - x[ym + x0] - x[yp + x0] - x[yc + xm] - x[yc + xp]
      }
    }
    return out
  }
  private static func rnSharpenDetails(_ l: [Double], _ w: Int, _ h: Int, _ shrp: Double) -> [Double] {
    guard shrp > 0 else { return l }
    let u = min(max(shrp / 100.0, 0.0), 1.0), beta = 0.512 * u * u
    let d1 = rnLap4(l, w, h), d2 = rnLap4(d1, w, h), d3 = rnLap4(d2, w, h)
    let c2 = 0.5 * beta * beta, c3 = (1.0 / 6.0) * beta * beta * beta
    return (0..<(w * h)).map { l[$0] + beta * d1[$0] + c2 * d2[$0] + c3 * d3[$0] }
  }
  private static func rnSurfaceBlur(_ plane: [Double], _ w: Int, _ h: Int, _ rad: Int, _ tRange: Double) throws -> [Double] {
    let invT = 1.0 / max(tRange, 1e-9)
    var out = [Double](repeating: 0, count: w * h)
    for y in 0..<h {
      try Task.checkCancellation()
      for x in 0..<w {
        let ctr = plane[y * w + x]
        var sumW = 0.0, sumV = 0.0
        for dy in -rad...rad {
          let base = min(max(y + dy, 0), h - 1) * w
          for dx in -rad...rad {
            let v = plane[base + min(max(x + dx, 0), w - 1)]
            let wt = 1.0 - abs(v - ctr) * invT
            if wt > 0 { sumW += wt; sumV += wt * v }
          }
        }
        out[y * w + x] = sumW > 0 ? sumV / sumW : ctr
      }
    }
    return out
  }

  static func denoise(_ input:[[Float]],_ w:Int,_ h:Int,_ s:ReduceNoiseSettings,_ matrix:Transform2D)throws->[[Float]] {
    let n = w * h
    var output = input
    let needsLab = s.strength > 0 || s.removeJpegArtifact || s.sharpenDetails > 0 || s.reduceColorNoise > 0
    if needsLab {
      var lCh = [Double](repeating: 0, count: n)
      var aCh = [Double](repeating: 0, count: n)
      var bCh = [Double](repeating: 0, count: n)
      for i in 0..<n {
        let (l, a, b) = rnSrgbToLabD50(Double(input[0][i]), Double(input[1][i]), Double(input[2][i]))
        lCh[i] = l; aCh[i] = a; bCh[i] = b
      }
      if s.strength > 0 {
        lCh = try rnPyramidDenoise(lCh, w, h, s.strength, s.preserveDetails)
      }
      if s.removeJpegArtifact, w > 2, h > 2 {
        lCh = rnRemoveJpeg(lCh, w, h, matrix)
      }
      if s.sharpenDetails > 0 {
        lCh = rnSharpenDetails(lCh, w, h, s.sharpenDetails)
      }
      if s.reduceColorNoise > 0 {
        let clns = min(max(s.reduceColorNoise, 0.0), 100.0)
        let rad = max(1, Int(floor(1.0 + 0.12 * clns)))
        let tRange = 7.5 * Double(rad)
        aCh = try rnSurfaceBlur(aCh, w, h, rad, tRange)
        bCh = try rnSurfaceBlur(bCh, w, h, rad, tRange)
      }
      for i in 0..<n {
        let (r, g, b) = rnLabD50ToSrgb(min(max(lCh[i], 0.0), 100.0), aCh[i], bCh[i])
        output[0][i] = Float(r); output[1][i] = Float(g); output[2][i] = Float(b)
      }
    }
    for (c,key) in ReduceNoiseSettings.channels.enumerated() {
      if let settings = s.perChannel[key] {
        output[c] = try smooth(output[c], w, h, settings.strength, settings.preserveDetails)
      }
    }
    return output
  }
}
