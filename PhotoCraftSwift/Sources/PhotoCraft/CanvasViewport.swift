import Foundation
import PhotoCraftCore
import PhotoCraftImaging

/// Display geometry only: zoom is backing pixels per image pixel; pan is in AppKit points.
struct CanvasViewport {
  static let minimumZoom = 0.0001
  static let maximumZoom = 128.0
  // Photoshop's measured View presets begin at 0.5% for the reference canvas.
  // Retain smaller stops for navigating Photato's largest sparse canvases.
  static let steps: [Double] = [
    minimumZoom, 0.0002, 0.0005, 0.001, 0.002, 0.0033,
    0.005, 0.007, 0.01, 0.015, 0.02, 0.03, 0.04, 0.05, 0.0625,
    1.0 / 12, 0.125, 1.0 / 6, 0.25, 1.0 / 3, 0.5, 2.0 / 3,
    1, 2, 3, 4, 5, 6, 7, 8, 12, 16, 32, 64, maximumZoom,
  ]
  var documentSize: CGSize
  var size: CGSize
  var backingScale: Double
  var zoom: Double
  var pan: CGSize
  var flippedHorizontal: Bool = false

  static func bounded(_ value: Double) -> Double {
    value.isFinite ? min(maximumZoom, max(minimumZoom, value)) : 1
  }
  static func step(from value: Double, inward: Bool) -> Double {
    let current = bounded(value)
    // A percentage typed from the two-decimal readout is still the same stop.
    let tolerance = 0.00005
    return inward
      ? steps.first(where: { $0 > current + tolerance }) ?? maximumZoom
      : steps.reversed().first(where: { $0 < current - tolerance }) ?? minimumZoom
  }
  var backing: Double { backingScale.isFinite && backingScale > 0 ? backingScale : 1 }
  var fitZoom: Double {
    Self.bounded(
      min(
        max(1, size.width - 40) * backing / max(1, documentSize.width),
        max(1, size.height - 40) * backing / max(1, documentSize.height)))
  }
  var resolvedZoom: Double { zoom > 0 ? Self.bounded(zoom) : min(1, fitZoom) }
  var scale: Double { resolvedZoom / backing }
  var largeCanvasRequest: (region: IntRect, width: Int, height: Int) {
    let a = documentPoint(at: .zero), b = documentPoint(at: CGPoint(x: size.width, y: size.height))
    let x0 = max(0, min(Int(documentSize.width) - 1, Int(floor(a.x))))
    let y0 = max(0, min(Int(documentSize.height) - 1, Int(floor(a.y))))
    let x1 = max(x0 + 1, min(Int(documentSize.width), Int(ceil(b.x))))
    let y1 = max(y0 + 1, min(Int(documentSize.height), Int(ceil(b.y))))
    let region = IntRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    let scale = min(1, resolvedZoom, sqrt(4_194_304 / Double(region.width * region.height)))
    return (region, max(1, Int(floor(Double(region.width) * scale))), max(1, Int(floor(Double(region.height) * scale))))
  }
  struct ScrollAxisMetrics: Equatable {
    let canScroll: Bool
    let maxPan: Double
    let scrollableSpan: Double
    let knobProportion: Double
    let fraction: Double
  }

  /// Authoritative scrollbar & pan bounds calibrated to current document pixel size,
  /// zoom level, and viewport dimensions so the document can never scroll off-screen.
  func scrollMetrics(vertical: Bool) -> ScrollAxisMetrics {
    let vp = vertical ? size.height : size.width
    let dim = vertical ? documentSize.height : documentSize.width
    let content = dim * scale
    let currentPan = vertical ? pan.height : pan.width
    guard vp > 1, content > vp + 0.5 else {
      return ScrollAxisMetrics(
        canScroll: false, maxPan: 0, scrollableSpan: max(1, vp), knobProportion: 1, fraction: 0.5)
    }
    let margin = min(48.0, vp * 0.10)
    let span = content + 2.0 * margin
    let maxPan = max(0, (span - vp) * 0.5)
    let knob = min(1.0, max(0.06, vp / span))
    let clamped = min(maxPan, max(-maxPan, currentPan))
    let frac = maxPan > 0.001 ? min(1.0, max(0.0, 0.5 - clamped / (2.0 * maxPan))) : 0.5
    return ScrollAxisMetrics(
      canScroll: true, maxPan: maxPan, scrollableSpan: span, knobProportion: knob, fraction: frac)
  }

  func clampedPan(_ value: CGSize) -> CGSize {
    guard size.width > 1, size.height > 1 else { return value }
    let hx = scrollMetrics(vertical: false)
    let vy = scrollMetrics(vertical: true)
    return CGSize(
      width: hx.canScroll ? min(hx.maxPan, max(-hx.maxPan, value.width)) : 0,
      height: vy.canScroll ? min(vy.maxPan, max(-vy.maxPan, value.height)) : 0
    )
  }

  var imageRect: CGRect {
    let width = documentSize.width * scale
    let height = documentSize.height * scale
    return CGRect(
      x: (size.width - width) / 2 + pan.width,
      y: (size.height - height) / 2 + pan.height, width: width, height: height)
  }
  func documentPoint(at point: CGPoint) -> CGPoint {
    let rawX = (point.x - imageRect.minX) / scale
    return CGPoint(
      x: flippedHorizontal ? documentSize.width - rawX : rawX,
      y: (point.y - imageRect.minY) / scale)
  }
  func viewPoint(for docPoint: CGPoint) -> CGPoint {
    CGPoint(
      x: flippedHorizontal ? imageRect.maxX - docPoint.x * scale : imageRect.minX + docPoint.x * scale,
      y: imageRect.minY + docPoint.y * scale)
  }
  func pan(for newZoom: Double, anchoredAt point: CGPoint) -> CGSize {
    let documentPoint = documentPoint(at: point)
    let scale = Self.bounded(newZoom) / backing
    return CGSize(
      width: point.x - size.width / 2 + (documentSize.width / 2 - documentPoint.x) * scale,
      height: point.y - size.height / 2 + (documentSize.height / 2 - documentPoint.y) * scale)
  }
  static func percentage(_ zoom: Double) -> String {
    (bounded(zoom) * 100).formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
      + "%"
  }
  static func parsePercentage(_ text: String, locale: Locale = .current) -> Double? {
    var number = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if number.hasSuffix("%") { number.removeLast() }
    number = number.trimmingCharacters(in: .whitespacesAndNewlines)
    if let separator = locale.decimalSeparator, separator != "." {
      number = number.replacingOccurrences(of: separator, with: ".")
    }
    guard let percent = Double(number), percent.isFinite,
      percent >= minimumZoom * 100, percent <= maximumZoom * 100
    else { return nil }
    return percent / 100
  }
}

extension EditorStore {
  var viewport: CanvasViewport {
    CanvasViewport(
      documentSize: CGSize(width: document.width, height: document.height),
      size: viewportSize, backingScale: viewportBackingScale, zoom: zoom, pan: pan,
      flippedHorizontal: canvasFlippedHorizontal)
  }
  var transformViewportRequest: RasterPreviewRequest? {
    guard document.width > Surface.maximumDensePixels / document.height else { return nil }
    let request = viewport.largeCanvasRequest
    return try? RasterPreviewRequest(region: request.region, width: request.width, height: request.height)
  }
  var effectiveZoom: Double { viewport.resolvedZoom }
  func updateViewport(size: CGSize, backingScale: Double) {
    let priorScale = min(1, effectiveZoom)
    let priorSize = viewportSize
    if viewportSize != size { viewportSize = size }
    let backing = backingScale.isFinite && backingScale > 0 ? backingScale : 1
    if viewportBackingScale != backing {
      let ratio = viewport.backing / backing
      pan = CGSize(width: pan.width * ratio, height: pan.height * ratio)
      viewportBackingScale = backing
    }
    // Initial fit is resolved once. Panel visibility and window resize do not silently change zoom.
    if zoom == 0 { zoom = viewport.resolvedZoom }
    if measuredZoom != effectiveZoom { measuredZoom = effectiveZoom }
    let clamped = viewport.clampedPan(pan)
    if clamped != pan { pan = clamped }
    // The initial render may still be preparing a different fit scale. Replace
    // it now so the first visible preview and first edit use this viewport.
    if priorScale != min(1, effectiveZoom) || (priorSize != size && document.width * document.height > Surface.maximumDensePixels) { render() }
    selectionTransform?.setTransformViewport(transformViewportRequest)
  }
  func preserveCurrentZoom() {
    if zoom == 0 {
      let resolved = effectiveZoom
      zoom = resolved
      measuredZoom = resolved
    }
  }
  func setZoom(_ value: Double, anchoredAt point: CGPoint? = nil, center: Bool = false,
    resizeFloatingWindow: Bool = true
  ) {
    let priorScale = min(1, effectiveZoom)
    let next = CanvasViewport.bounded(value)
    let rawPan =
      center
      ? .zero
      : viewport.pan(
        for: next,
        anchoredAt: point ?? CGPoint(x: viewportSize.width / 2, y: viewportSize.height / 2))
    zoom = next
    measuredZoom = next
    pan = viewport.clampedPan(rawPan)
    if resizeFloatingWindow { documentController?.documentWindows.resizeFloatingWindow(for: self) }
    if priorScale != min(1, effectiveZoom) { render() }
    selectionTransform?.setTransformViewport(transformViewportRequest)
  }
  func stepZoom(inward: Bool, anchoredAt point: CGPoint? = nil) {
    setZoom(CanvasViewport.step(from: effectiveZoom, inward: inward), anchoredAt: point)
  }
}
