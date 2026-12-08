import AppKit
import CoreGraphics
import CoreText
import Foundation
import PhotoCraftCore

/// Exact interoperability rasterizer for uncached PhotoCraft `.pcraft` text layers.
/// Ports the signed-area coverage rasterizer (`raster.rs`) and unhinted `F26Dot6`
/// TrueType outline evaluation (`render.rs`) while leaving native Photato text untouched.
enum OriginalTextRendering {
  struct Rendered {
    let surface: Surface
    let x: Int
    let y: Int
  }

  private struct Xform {
    var a, b, c, d, e, f: Double
    func apply(_ x: Double, _ y: Double) -> (Double, Double) {
      (a * x + c * y + e, b * x + d * y + f)
    }
    func mul(_ o: Xform) -> Xform {
      Xform(
        a: a * o.a + c * o.b, b: b * o.a + d * o.b,
        c: a * o.c + c * o.d, d: b * o.c + d * o.d,
        e: a * o.e + c * o.f + e, f: b * o.e + d * o.f + f
      )
    }
  }

  private struct BoundsSink {
    var rect: (Double, Double, Double, Double)?
    mutating func add(_ p: (Double, Double)) {
      guard p.0.isFinite && p.1.isFinite else { return }
      if let r = rect {
        rect = (min(r.0, p.0), min(r.1, p.1), max(r.2, p.0), max(r.3, p.1))
      } else {
        rect = (p.0, p.1, p.0, p.1)
      }
    }
    mutating func line(_ p0: (Double, Double), _ p1: (Double, Double)) {
      add(p0); add(p1)
    }
  }

  private struct Coverage {
    let width: Int
    let height: Int
    var acc: [Float]
    init(width: Int, height: Int) {
      self.width = width
      self.height = height
      self.acc = Array(repeating: 0, count: width * height + 2)
    }
    mutating func line(_ p0: (Double, Double), _ p1: (Double, Double)) {
      let w = Float(width), h = Float(height)
      if p0.1 == p1.1 || !(p0.0.isFinite && p0.1.isFinite && p1.0.isFinite && p1.1.isFinite) { return }
      let dir: Float
      let q0: (Double, Double), q1: (Double, Double)
      if p0.1 < p1.1 { dir = 1; q0 = p0; q1 = p1 } else { dir = -1; q0 = p1; q1 = p0 }
      let x0 = Float(q0.0), y0 = Float(q0.1), x1 = Float(q1.0), y1 = Float(q1.1)
      if y1 <= 0 || y0 >= h { return }
      let dxdy = (x1 - x0) / (y1 - y0)
      var x = x0
      let ys = max(y0, 0)
      if y0 < 0 { x -= y0 * dxdy }
      let ye = min(y1, h)
      let stride = width
      var y = ys
      var row = Int(floorf(ys))
      while y < ye {
        let ynext = min(Float(row + 1), ye)
        let dy = ynext - y
        let xnext = x + dxdy * dy
        let d = dy * dir
        let xa = min(max(x < xnext ? x : xnext, 0), w)
        let xb = min(max(x < xnext ? xnext : x, 0), w)
        let ls = row * stride
        let x0f = floorf(xa), x0i = Int(x0f)
        let x1c = ceilf(xb), x1i = Int(x1c)
        if x1i <= x0i + 1 {
          let xmf = 0.5 * (xa + xb) - x0f
          acc[ls + x0i] += d - d * xmf
          acc[ls + x0i + 1] += d * xmf
        } else {
          let s = 1 / (xb - xa)
          let x0frac = xa - x0f
          let a0 = 0.5 * s * (1 - x0frac) * (1 - x0frac)
          let x1frac = xb - x1c + 1
          let am = 0.5 * s * x1frac * x1frac
          acc[ls + x0i] += d * a0
          if x1i == x0i + 2 {
            acc[ls + x0i + 1] += d * (1 - a0 - am)
          } else {
            let a1 = s * (1.5 - x0frac)
            acc[ls + x0i + 1] += d * (a1 - a0)
            if x0i + 2 < x1i - 1 {
              for xi in (x0i + 2)..<(x1i - 1) { acc[ls + xi] += d * s }
            }
            let a2 = a1 + Float(x1i - x0i - 3) * s
            acc[ls + x1i - 1] += d * (1 - a2 - am)
          }
          acc[ls + x1i] += d * am
        }
        x = xnext
        y = ynext
        row += 1
      }
    }
    func finish() -> [Float] {
      let n = width * height
      var out = [Float]()
      out.reserveCapacity(n)
      var sum: Float = 0
      for i in 0..<n {
        sum += acc[i]
        out.append(min(abs(sum), 1))
      }
      return out
    }
  }

  private struct Pen {
    let xf: Xform
    var start: (Double, Double) = (0, 0)
    var last: (Double, Double) = (0, 0)
    let tol: Double = 0.03
    let emit: ((Double, Double), (Double, Double)) -> Void

    mutating func to(_ p: (Double, Double)) {
      emit(last, p)
      last = p
    }
    func segments(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double)) -> Int {
      let dx = a.0 - 2 * b.0 + c.0
      let dy = a.1 - 2 * b.1 + c.1
      let dd = sqrt(dx * dx + dy * dy)
      return min(100, max(1, Int(ceil(sqrt(0.75 * dd / tol)))))
    }
    mutating func moveTo(_ x: Float, _ y: Float) {
      close()
      let p = xf.apply(Double(x), Double(y))
      start = p
      last = p
    }
    mutating func lineTo(_ x: Float, _ y: Float) {
      to(xf.apply(Double(x), Double(y)))
    }
    mutating func quadTo(_ cx0: Float, _ cy0: Float, _ x: Float, _ y: Float) {
      let a = last
      let b = xf.apply(Double(cx0), Double(cy0))
      let c = xf.apply(Double(x), Double(y))
      let n = segments(a, b, c)
      for i in 1...n {
        let t = Double(i) / Double(n), mt = 1 - t
        to((mt * mt * a.0 + 2 * mt * t * b.0 + t * t * c.0,
            mt * mt * a.1 + 2 * mt * t * b.1 + t * t * c.1))
      }
    }
    mutating func close() {
      if last.0 != start.0 || last.1 != start.1 { to(start) }
    }
  }

  private struct TrueTypeOutlines {
    let upem: UInt16
    let locaFmt: Int16
    let loca: [UInt8]
    let glyf: [UInt8]

    init?(_ font: CTFont) {
      guard let headData = CTFontCopyTable(font, CTFontTableTag(kCTFontTableHead), []) as Data?,
            let locaData = CTFontCopyTable(font, CTFontTableTag(kCTFontTableLoca), []) as Data?,
            let glyfData = CTFontCopyTable(font, CTFontTableTag(kCTFontTableGlyf), []) as Data?,
            headData.count >= 52
      else { return nil }
      let head = [UInt8](headData)
      upem = UInt16(head[18]) << 8 | UInt16(head[19])
      locaFmt = Int16(bitPattern: UInt16(head[50]) << 8 | UInt16(head[51]))
      guard upem > 0, locaFmt == 0 || locaFmt == 1 else { return nil }
      loca = [UInt8](locaData)
      glyf = [UInt8](glyfData)
    }

    private func u16(_ buf: [UInt8], _ o: Int) -> UInt16 {
      UInt16(buf[o]) << 8 | UInt16(buf[o + 1])
    }
    private func i16(_ buf: [UInt8], _ o: Int) -> Int16 {
      Int16(bitPattern: u16(buf, o))
    }
    private func u32(_ buf: [UInt8], _ o: Int) -> UInt32 {
      UInt32(buf[o]) << 24 | UInt32(buf[o + 1]) << 16 | UInt32(buf[o + 2]) << 8 | UInt32(buf[o + 3])
    }

    private static func computeScale(upem: UInt16, ppem: Float) -> Int32 {
      let ppem26 = Int64((ppem * 64).rounded())
      return Int32((ppem26 * 0x10000 + Int64(upem) / 2) / Int64(upem))
    }

    private static func mulFix(_ a: Int32, _ b: Int32) -> Int32 {
      var sign: Int64 = 1
      var ua = Int64(a), ub = Int64(b)
      if ua < 0 { ua = -ua; sign = -sign }
      if ub < 0 { ub = -ub; sign = -sign }
      let prod = (ua * ub + 0x8000) >> 16
      return Int32(sign < 0 ? -prod : prod)
    }

    func drawGlyph(_ gid: Int, sizePx: Float, pen: inout Pen, offsetX: Int32 = 0, offsetY: Int32 = 0, depth: Int = 0) {
      guard depth < 8, gid >= 0 else { return }
      let g0: Int, g1: Int
      if locaFmt == 0 {
        guard (gid + 1) * 2 + 2 <= loca.count else { return }
        g0 = Int(u16(loca, gid * 2)) * 2
        g1 = Int(u16(loca, (gid + 1) * 2)) * 2
      } else {
        guard (gid + 1) * 4 + 4 <= loca.count else { return }
        g0 = Int(u32(loca, gid * 4))
        g1 = Int(u32(loca, (gid + 1) * 4))
      }
      guard g0 < g1, g1 <= glyf.count, g0 + 10 <= glyf.count else { return }
      let nc = Int(i16(glyf, g0))
      if nc == 0 { return }
      let scale = Self.computeScale(upem: upem, ppem: sizePx)
      if nc < 0 {
        var p = g0 + 10
        while p + 4 <= g1 {
          let flags = u16(glyf, p); p += 2
          let subGid = Int(u16(glyf, p)); p += 2
          let dx: Int32, dy: Int32
          if (flags & 1) != 0 {
            guard p + 4 <= g1 else { return }
            dx = (flags & 2) != 0 ? Int32(i16(glyf, p)) : Int32(u16(glyf, p)); p += 2
            dy = (flags & 2) != 0 ? Int32(i16(glyf, p)) : Int32(u16(glyf, p)); p += 2
          } else {
            guard p + 2 <= g1 else { return }
            dx = (flags & 2) != 0 ? Int32(Int8(bitPattern: glyf[p])) : Int32(glyf[p]); p += 1
            dy = (flags & 2) != 0 ? Int32(Int8(bitPattern: glyf[p])) : Int32(glyf[p]); p += 1
          }
          if (flags & 8) != 0 { p += 2 }
          else if (flags & 64) != 0 { p += 4 }
          else if (flags & 128) != 0 { p += 8 }
          let ox = Self.mulFix(dx, scale), oy = Self.mulFix(dy, scale)
          drawGlyph(subGid, sizePx: sizePx, pen: &pen, offsetX: offsetX + ox, offsetY: offsetY + oy, depth: depth + 1)
          if (flags & 32) == 0 { break }
        }
        return
      }
      var p = g0 + 10
      guard p + nc * 2 + 2 <= g1 else { return }
      var ends = [Int]()
      ends.reserveCapacity(nc)
      for _ in 0..<nc { ends.append(Int(u16(glyf, p))); p += 2 }
      let insLen = Int(u16(glyf, p)); p += 2 + insLen
      guard let lastEnd = ends.last, p <= g1 else { return }
      let npts = lastEnd + 1
      var flags = [UInt8]()
      flags.reserveCapacity(npts)
      while flags.count < npts && p < g1 {
        let f = glyf[p]; p += 1
        flags.append(f)
        if (f & 8) != 0 {
          guard p < g1 else { return }
          let rep = Int(glyf[p]); p += 1
          for _ in 0..<rep { flags.append(f) }
        }
      }
      guard flags.count == npts else { return }
      var xs = [Int32](), ys = [Int32]()
      xs.reserveCapacity(npts); ys.reserveCapacity(npts)
      var x: Int32 = 0
      for f in flags {
        if (f & 2) != 0 {
          guard p < g1 else { return }
          let dx = Int32(glyf[p]); p += 1
          x += (f & 16) != 0 ? dx : -dx
        } else if (f & 16) == 0 {
          guard p + 2 <= g1 else { return }
          x += Int32(i16(glyf, p)); p += 2
        }
        xs.append(x)
      }
      var y: Int32 = 0
      for f in flags {
        if (f & 4) != 0 {
          guard p < g1 else { return }
          let dy = Int32(glyf[p]); p += 1
          y += (f & 32) != 0 ? dy : -dy
        } else if (f & 32) == 0 {
          guard p + 2 <= g1 else { return }
          y += Int32(i16(glyf, p)); p += 2
        }
        ys.append(y)
      }
      @inline(__always) func toFloat(_ v: Int32) -> Float { Float(v) / 64 }
      @inline(__always) func mid(_ a: (Int32, Int32), _ b: (Int32, Int32)) -> (Int32, Int32) {
        ((a.0 + b.0) / 2, (a.1 + b.1) / 2)
      }
      var pts = [(Int32, Int32, Bool)]()
      pts.reserveCapacity(npts)
      for i in 0..<npts {
        pts.append((Self.mulFix(xs[i], scale) + offsetX, Self.mulFix(ys[i], scale) + offsetY, (flags[i] & 1) != 0))
      }
      var startIdx = 0
      for endIdx in ends {
        guard endIdx >= startIdx, endIdx < pts.count else { break }
        let contour = pts[startIdx...endIdx]
        startIdx = endIdx + 1
        let first = contour[contour.startIndex]
        let last = contour[contour.index(before: contour.endIndex)]
        var idx = contour.startIndex
        if first.2 {
          pen.moveTo(toFloat(first.0), toFloat(first.1))
          idx = contour.index(after: idx)
        } else if last.2 {
          pen.moveTo(toFloat(last.0), toFloat(last.1))
        } else {
          let m = mid((first.0, first.1), (last.0, last.1))
          pen.moveTo(toFloat(m.0), toFloat(m.1))
        }
        var hasCtrl = false
        var ctrl: (Int32, Int32) = (0, 0)
        let limit = (!first.2 && last.2) ? contour.index(before: contour.endIndex) : contour.endIndex
        while idx < limit {
          let pt = contour[idx]
          idx = contour.index(after: idx)
          if pt.2 {
            if hasCtrl {
              pen.quadTo(toFloat(ctrl.0), toFloat(ctrl.1), toFloat(pt.0), toFloat(pt.1))
              hasCtrl = false
            } else {
              pen.lineTo(toFloat(pt.0), toFloat(pt.1))
            }
          } else {
            if hasCtrl {
              let m = mid(ctrl, (pt.0, pt.1))
              pen.quadTo(toFloat(ctrl.0), toFloat(ctrl.1), toFloat(m.0), toFloat(m.1))
            }
            ctrl = (pt.0, pt.1)
            hasCtrl = true
          }
        }
        if hasCtrl {
          if first.2 {
            pen.quadTo(toFloat(ctrl.0), toFloat(ctrl.1), toFloat(first.0), toFloat(first.1))
          } else if last.2 {
            pen.quadTo(toFloat(ctrl.0), toFloat(ctrl.1), toFloat(last.0), toFloat(last.1))
          } else {
            let m = mid((first.0, first.1), (last.0, last.1))
            pen.quadTo(toFloat(ctrl.0), toFloat(ctrl.1), toFloat(m.0), toFloat(m.1))
          }
        }
        pen.close()
      }
    }
  }

  static func render(_ layer: Layer, in document: CraftDocument) throws -> Rendered? {
    guard document.sourceMetadata?["pcraft.manifest"] != nil,
          case .text(let text) = layer.content,
          let appearance = text.pristineSourceAppearance,
          appearance.pixels == nil,
          let typography = text.typography,
          typography.kind == .point,
          typography.writingOrientation == .horizontal,
          typography.geometry?.isActive != true,
          !text.text.isEmpty,
          !text.text.contains("\n"), !text.text.contains("\r"),
          typography.runs.count <= 1
    else { return nil }
    let style = typography.runs.first?.style ?? typography.defaultStyle
    let paragraph = typography.runs.first?.paragraph ?? typography.defaultParagraph
    guard paragraph.alignment == .left,
          paragraph.startIndent == 0, paragraph.firstIndent == 0,
          !style.underline, !style.strikethrough,
          style.tracking == 0,
          (style.characterFormatting?.manualKerning ?? 0) == 0,
          style.characterFormatting?.fauxBold != true,
          style.characterFormatting?.fauxItalic != true,
          style.characterFormatting?.caps != .allCaps,
          style.characterFormatting?.caps != .smallCaps,
          style.characterFormatting?.kerning != .optical,
          style.characterFormatting?.kerning != .off
    else { return nil }
    let nsFont = try NativeFonts.font(style, dpi: document.pixelsPerInch)
    let ctFont = nsFont as CTFont
    guard let outlines = TrueTypeOutlines(ctFont) else { return nil }
    let sizePx = Float(style.size * document.pixelsPerInch / 72)
    let attr = NSAttributedString(string: text.text, attributes: [kCTFontAttributeName as NSAttributedString.Key: ctFont])
    let line = CTLineCreateWithAttributedString(attr)
    guard let runs = CTLineGetGlyphRuns(line) as? [CTRun], !runs.isEmpty else { return nil }
    var glyphs: [(CGGlyph, CGPoint)] = []
    for run in runs {
      let count = CTRunGetGlyphCount(run)
      guard count > 0 else { continue }
      var g = Array(repeating: CGGlyph(0), count: count)
      var p = Array(repeating: CGPoint.zero, count: count)
      CTRunGetGlyphs(run, CFRangeMake(0, count), &g)
      CTRunGetPositions(run, CFRangeMake(0, count), &p)
      for i in 0..<count { glyphs.append((g[i], p[i])) }
    }
    guard !glyphs.isEmpty else { return nil }
    let t = appearance.textTransform
    let docXf = Xform(a: t.a, b: t.b, c: t.c, d: t.d, e: t.tx, f: t.ty)
    let hs = style.horizontalScale > 0 ? style.horizontalScale : 1
    let vs = style.verticalScale > 0 ? style.verticalScale : 1
    let shift = style.baseline * document.pixelsPerInch / 72

    var bounds = BoundsSink()
    for (g, pos) in glyphs {
      let gx = Xform(a: hs, b: 0, c: 0, d: -vs, e: Double(Float(pos.x)), f: Double(Float(pos.y)) - shift)
      var pen = Pen(xf: docXf.mul(gx)) { p0, p1 in bounds.line(p0, p1) }
      outlines.drawGlyph(Int(g), sizePx: sizePx, pen: &pen)
      pen.close()
    }
    guard let r = bounds.rect else { return nil }
    let x0 = Int(floor(r.0)) - 1, y0 = Int(floor(r.1)) - 1
    let x1 = Int(ceil(r.2)) + 1, y1 = Int(ceil(r.3)) + 1
    let w = x1 - x0, h = y1 - y0
    guard w > 0, h > 0, w <= 32_768, h <= 32_768, w * h <= 16_777_216 else { return nil }

    var cov = Coverage(width: w, height: h)
    let shiftXf = Xform(a: 1, b: 0, c: 0, d: 1, e: -Double(x0), f: -Double(y0)).mul(docXf)
    for (g, pos) in glyphs {
      let gx = Xform(a: hs, b: 0, c: 0, d: -vs, e: Double(Float(pos.x)), f: Double(Float(pos.y)) - shift)
      var pen = Pen(xf: shiftXf.mul(gx)) { p0, p1 in cov.line(p0, p1) }
      outlines.drawGlyph(Int(g), sizePx: sizePx, pen: &pen)
      pen.close()
    }
    let mask = cov.finish()
    let antialiasNone = (typography.antialiasMode == .none) || !typography.antialias
    let color = style.color
    let alpha = min(max(color.a, 0), 1)
    let encoding: SurfaceColorEncoding = document.depth == .f32 ? .linearRGB : .sRGB
    var surface = try Surface(width: w, height: h, depth: document.depth, fill: .clear, colorEncoding: encoding)
    for py in 0..<h {
      try Task.checkCancellation()
      for px in 0..<w {
        let raw = mask[py * w + px]
        let cv: Float = antialiasNone ? (raw >= 0.5 ? 1 : 0) : raw
        let s = cv * alpha
        guard s > 0 else { continue }
        let pr = min(max((color.r * s) / s, 0), 1)
        let pg = min(max((color.g * s) / s, 0), 1)
        let pb = min(max((color.b * s) / s, 0), 1)
        let pixel = Pixel(pr, pg, pb, s)
        if document.depth == .f32 {
          surface.setLinearPixel(x: px, y: py, pixel)
        } else {
          surface.setPixel(x: px, y: py, pixel)
        }
      }
    }
    return Rendered(surface: surface, x: x0, y: y0)
  }
}
