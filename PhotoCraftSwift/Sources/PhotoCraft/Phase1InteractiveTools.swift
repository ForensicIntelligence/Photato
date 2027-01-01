import AppKit
import PhotoCraftCore
import PhotoCraftImaging
import SwiftUI

// MARK: - Phase 1 Interactive Tools State & EditorStore Methods (9 Remaining Toolbar Tools)

struct Phase1CanvasGestureState {
  var perspectiveCornerIndex: Int?
  var perspectiveMovingAll = false
  var perspectiveOriginQuad: PerspectiveCropQuad?
  var sliceDragStart: PathPoint?
  var rulerDraggingProtractor = false
  var rotateViewStartAngle: Double = 0
  var rotateViewInitialDegrees: Double = 0
  var activeTool: EditorTool?
}

@MainActor extension EditorStore {
  // MARK: 1. Perspective Crop Tool

  func ensurePerspectiveCropQuad() {
    if perspectiveCropQuad == nil {
      let insetX = Double(document.width) * 0.08
      let insetY = Double(document.height) * 0.08
      perspectiveCropQuad = PerspectiveCropQuad(
        topLeft: PathPoint(insetX, insetY),
        topRight: PathPoint(Double(document.width) - insetX, insetY),
        bottomRight: PathPoint(Double(document.width) - insetX, Double(document.height) - insetY),
        bottomLeft: PathPoint(insetX, Double(document.height) - insetY))
    }
  }

  func resetPerspectiveCropQuad() {
    perspectiveCropQuad = PerspectiveCropQuad.fromRect(
      IntRect(x: 0, y: 0, width: document.width, height: document.height))
    status = "Perspective Crop reset to canvas"
  }

  func cancelPerspectiveCrop() {
    perspectiveCropQuad = nil
    status = "Perspective Crop cancelled"
  }

  func commitPerspectiveCrop() {
    guard let quad = perspectiveCropQuad, canBeginLayerCreation, historyOperation == nil else { return }
    let wOpt = Int(perspectiveCropWidth.trimmingCharacters(in: .whitespacesAndNewlines))
    let hOpt = Int(perspectiveCropHeight.trimmingCharacters(in: .whitespacesAndNewlines))
    let resOpt = Double(perspectiveCropResolution.trimmingCharacters(in: .whitespacesAndNewlines))
    perspectiveCropQuad = nil
    performGeometry(label: "Perspective Crop") { source in
      let next = try Phase1DocumentImaging.applyPerspectiveCrop(
        to: source, quad: quad,
        outputWidth: (wOpt ?? 0) > 0 ? wOpt : nil,
        outputHeight: (hOpt ?? 0) > 0 ? hOpt : nil,
        resolution: (resOpt ?? 0) > 0 ? resOpt : nil)
      return .preparedAction(.init(source: source, result: next, title: "Perspective Crop"))
    }
  }

  // MARK: 2. Slice Tool

  var selectedSlice: DocumentSlice? {
    guard let id = selectedSliceID else { return nil }
    return documentSlices.first(where: { $0.id == id })
  }

  @discardableResult
  func createUserSlice(bounds: IntRect, name: String? = nil) -> DocumentSlice? {
    guard !slicesLocked, bounds.width >= 2, bounds.height >= 2 else { return nil }
    let nextNum = documentSlices.count + 1
    let slice = DocumentSlice(
      name: name ?? "Slice \(nextNum)",
      bounds: bounds,
      layerID: nil)
    documentSlices.append(slice)
    selectedSliceID = slice.id
    viewOverlays.slices = true
    viewOverlays.extrasVisible = true
    status = "Created \(slice.name) (\(bounds.width) × \(bounds.height))"
    return slice
  }

  func deleteSelectedSlice() {
    guard !slicesLocked, let id = selectedSliceID else { return }
    documentSlices.removeAll { $0.id == id }
    selectedSliceID = documentSlices.last?.id
    status = "Deleted slice"
  }

  func divideSelectedSlice(rows: Int, columns: Int) {
    guard !slicesLocked, let id = selectedSliceID,
          let idx = documentSlices.firstIndex(where: { $0.id == id })
    else { return }
    do {
      let pieces = try SliceToolEngine.divide(documentSlices[idx], rows: rows, columns: columns)
      documentSlices.replaceSubrange(idx...idx, with: pieces)
      selectedSliceID = pieces.first?.id
      status = "Divided slice into \(rows) × \(columns)"
    } catch {
      self.error = error.localizedDescription
    }
  }

  func exportSlicesToDirectory(_ directory: URL) {
    do {
      let urls = try SliceAssetExporter.exportSlices(from: document, slices: documentSlices, to: directory)
      status = "Exported \(urls.count) slice\(urls.count == 1 ? "" : "s") to \(directory.lastPathComponent)"
    } catch {
      self.error = error.localizedDescription
    }
  }

  // MARK: 3. Color Sampler Tool

  func handleColorSamplerClick(at point: PathPoint, remove: Bool) {
    if remove {
      if ColorSamplerEngine.removeNearest(in: &colorSamplers, to: point) {
        status = "Removed color sampler"
      }
      return
    }
    if let added = ColorSamplerEngine.addSampler(to: &colorSamplers, at: point, sampleSize: colorSamplerSize) {
      let readout = colorSamplerReadout(for: added)
      status = "Sampler #\(added.number): RGB(\(readout.r8), \(readout.g8), \(readout.b8)) \(readout.hex)"
    } else {
      status = "Maximum of \(ColorSamplerEngine.maxSamplers) color samplers reached"
    }
  }

  func clearColorSamplers() {
    colorSamplers.removeAll()
    status = "Cleared all color samplers"
  }

  func colorSamplerReadout(for sampler: ColorSamplerPoint) -> ColorSampleReadout {
    if let surf = surface {
      return ColorSamplerEngine.sample(in: surf, at: sampler.x, y: sampler.y, sampleSize: sampler.sampleSize)
    }
    if let comp = try? Renderer.composite(document) {
      return ColorSamplerEngine.sample(in: comp, at: sampler.x, y: sampler.y, sampleSize: sampler.sampleSize)
    }
    return ColorSampleReadout(pixel: .clear)
  }

  // MARK: 4. Ruler Tool

  func clearRulerMeasurement() {
    rulerMeasurement = nil
    status = "Ruler cleared"
  }

  func straightenLayerFromRuler() {
    guard let m = rulerMeasurement, canBeginLayerCreation, historyOperation == nil else { return }
    let angle = m.straightenAngleDegrees
    guard abs(angle) > 0.01 else {
      status = "Layer is already aligned"
      return
    }
    rulerMeasurement = nil
    let bgColor = backgroundColor
    performGeometry(label: "Straighten Layer") { _ in
      .rotateCanvasAngle(ArbitraryCanvasRotation(degrees: angle, background: bgColor))
    }
  }

  // MARK: 5. Count Tool (Multi-Group)

  var activeCountGroupIndex: Int {
    if countGroups.isEmpty { countGroups = [CountToolGroup()] }
    if let id = activeCountGroupID, let idx = countGroups.firstIndex(where: { $0.id == id }) {
      return idx
    }
    return 0
  }

  func syncFlattenedCountMarkers() {
    countMarkers = countGroups.filter(\.visible).flatMap(\.markers)
  }

  func handleCountClick(at point: PathPoint, remove: Bool) {
    if countGroups.isEmpty { countGroups = [CountToolGroup()] }
    let idx = activeCountGroupIndex
    if remove {
      if countGroups[idx].removeNearestMarker(to: point) {
        syncFlattenedCountMarkers()
        status = "\(countGroups[idx].name): \(countGroups[idx].markers.count) markers"
      }
    } else {
      let m = countGroups[idx].addMarker(at: point)
      syncFlattenedCountMarkers()
      viewOverlays.count = true
      viewOverlays.extrasVisible = true
      status = "\(countGroups[idx].name): #\(m.number)"
    }
  }

  func addCountGroup(name: String? = nil) {
    let palette: [Pixel] = [
      Pixel(0.18, 0.52, 0.98, 1),
      Pixel(0.95, 0.30, 0.25, 1),
      Pixel(0.15, 0.78, 0.42, 1),
      Pixel(0.96, 0.65, 0.12, 1),
      Pixel(0.68, 0.32, 0.94, 1),
    ]
    let nextIdx = countGroups.count + 1
    let color = palette[countGroups.count % palette.count]
    let group = CountToolGroup(name: name ?? "Count Group \(nextIdx)", color: color)
    countGroups.append(group)
    activeCountGroupID = group.id
    syncFlattenedCountMarkers()
    status = "Created \(group.name)"
  }

  func clearActiveCountGroup() {
    guard !countGroups.isEmpty else { return }
    let idx = activeCountGroupIndex
    countGroups[idx].clear()
    syncFlattenedCountMarkers()
    status = "Cleared \(countGroups[idx].name)"
  }

  func deleteActiveCountGroup() {
    guard countGroups.count > 1 else {
      clearActiveCountGroup()
      return
    }
    let idx = activeCountGroupIndex
    countGroups.remove(at: idx)
    activeCountGroupID = countGroups.first?.id
    syncFlattenedCountMarkers()
    status = "Deleted count group"
  }

  // MARK: 6 & 7. History Brush & Art History Brush

  func historyBrushSourceDocument() -> CraftDocument {
    let idx = max(0, min(historyStateLabels.count - 1, historyBrushSourceIndex))
    let undoCount = session.undoStack.count
    if idx == undoCount {
      return document
    } else if idx < undoCount {
      return (try? session.undoStack[idx].restoredDocument()) ?? document
    } else {
      let redoOffset = idx - undoCount - 1
      let reversedRedo = Array(session.redoStack.reversed())
      if reversedRedo.indices.contains(redoOffset) {
        return (try? reversedRedo[redoOffset].restoredDocument()) ?? document
      }
      return document
    }
  }

  func commitHistoryBrushStroke(points: [StrokePoint], artistic: Bool) {
    guard !points.isEmpty, canBeginLayerCreation, historyOperation == nil,
          let layerID = activeLayer?.id
    else { return }
    let sourceDoc = historyBrushSourceDocument()
    let brushCopy = brush
    let blendMode = historyBrushBlendMode
    let artOpts = artHistoryOptions
    let label = artistic ? "Art History Brush" : "History Brush"
    performGeometry(label: label) { current in
      let next: CraftDocument
      if artistic {
        next = try Phase1DocumentImaging.paintArtHistoryStroke(
          onto: current, layerID: layerID, sourceDocument: sourceDoc,
          points: points, brush: brushCopy, options: artOpts)
      } else {
        next = try Phase1DocumentImaging.paintHistoryStroke(
          onto: current, layerID: layerID, sourceDocument: sourceDoc,
          points: points, brush: brushCopy, blendMode: blendMode)
      }
      return .preparedAction(.init(source: current, result: next, title: label))
    }
  }

  // MARK: 8. Type Mask Tool

  func beginTypeMask(at point: PathPoint) {
    typeMaskOrigin = point
    typeMaskEditing = true
    status = "Type Mask active — enter text in Options Bar and click Commit Selection"
  }

  func cancelTypeMask() {
    typeMaskOrigin = nil
    typeMaskEditing = false
    status = "Type Mask cancelled"
  }

  func commitTypeMask(text: String? = nil, mode: SelectionMode? = nil) {
    guard canBeginLayerCreation, historyOperation == nil else { return }
    let content = (text ?? typeMaskText).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !content.isEmpty else {
      error = "Enter text for the Type Mask selection."
      return
    }
    let origin = typeMaskOrigin ?? PathPoint(Double(document.width) * 0.12, Double(document.height) * 0.25)
    let font = fontName
    let size = fontSize
    let orientation = typeMaskOrientation
    let selMode = mode ?? selectionMode
    let aa = selectionAntiAlias
    typeMaskEditing = false
    typeMaskOrigin = nil
    performGeometry(label: orientation.rawValue) { current in
      let next = try TypeMaskRasterizer.applyTypeMask(
        to: current, text: content, fontName: font, fontSize: size,
        origin: origin, orientation: orientation, mode: selMode, antiAlias: aa)
      return .preparedAction(.init(source: current, result: next, title: orientation.rawValue))
    }
  }

  // MARK: 9. Rotate View Tool

  func setCanvasRotation(_ degrees: Double, snapped: Bool = false) {
    canvasRotationDegrees = snapped ? ViewRotationMath.snapped(degrees) : ViewRotationMath.normalize(degrees)
  }

  func resetCanvasRotation() {
    canvasRotationDegrees = 0
    status = "View rotation reset to 0°"
  }
}

// MARK: - CraftCanvas Gesture Handling & Overlays for the 9 Phase 1 Tools

@MainActor extension CraftCanvas {
  func beginPhase1ToolGesture(_ event: NSEvent, at p: CGPoint) -> Bool {
    guard !spaceHeld else { return false }
    let pt = PathPoint(p.x, p.y)
    switch store.tool {
    case .perspectiveCrop:
      store.ensurePerspectiveCropQuad()
      if let quad = store.perspectiveCropQuad {
        let tol = 12.0 / max(0.05, Double(scale))
        if let idx = quad.corners.enumerated().first(where: { hypot($0.element.x - pt.x, $0.element.y - pt.y) <= tol })?.offset {
          phase1Gesture.perspectiveCornerIndex = idx
          phase1Gesture.perspectiveMovingAll = false
          phase1Gesture.perspectiveOriginQuad = quad
        } else {
          phase1Gesture.perspectiveCornerIndex = nil
          phase1Gesture.perspectiveMovingAll = true
          phase1Gesture.perspectiveOriginQuad = quad
        }
        start = p
        phase1Gesture.activeTool = .perspectiveCrop
      }
      needsDisplay = true
      return true

    case .slice:
      if !store.slicesLocked, let hit = SliceToolEngine.sliceAt(point: pt, in: store.documentSlices),
         event.modifierFlags.contains(.command) {
        store.selectedSliceID = hit.id
        needsDisplay = true
        return true
      }
      phase1Gesture.sliceDragStart = pt
      phase1Gesture.activeTool = .slice
      store.sliceDragRect = IntRect(x: Int(pt.x), y: Int(pt.y), width: 0, height: 0)
      needsDisplay = true
      return true

    case .colorSampler:
      store.handleColorSamplerClick(at: pt, remove: event.modifierFlags.contains(.option))
      needsDisplay = true
      return true

    case .ruler:
      let option = event.modifierFlags.contains(.option)
      if option, let existing = store.rulerMeasurement {
        phase1Gesture.rulerDraggingProtractor = true
        store.rulerMeasurement = RulerMeasurement(start: existing.start, end: existing.end, protractorEnd: pt)
      } else {
        phase1Gesture.rulerDraggingProtractor = false
        store.rulerMeasurement = RulerMeasurement(start: pt, end: pt)
      }
      phase1Gesture.activeTool = .ruler
      needsDisplay = true
      return true

    case .count:
      store.handleCountClick(at: pt, remove: event.modifierFlags.contains(.option))
      needsDisplay = true
      return true

    case .historyBrush, .artHistoryBrush:
      let tablet = event.subtype == .tabletPoint
      let pressure = tablet ? unit(event.pressure) : 1
      store.historyStrokePoints = [StrokePoint(
        x: pt.x, y: pt.y, pressure: pressure,
        tiltX: tablet ? Double(event.tilt.x) * 90 : nil,
        tiltY: tablet ? Double(event.tilt.y) * 90 : nil,
        rotation: tablet ? Double(event.rotation) : nil)]
      phase1Gesture.activeTool = store.tool
      needsDisplay = true
      return true

    case .typeMask:
      store.beginTypeMask(at: pt)
      needsDisplay = true
      return true

    case .rotateView:
      let loc = convert(event.locationInWindow, from: nil)
      let center = CGPoint(x: imageRect.midX, y: imageRect.midY)
      phase1Gesture.rotateViewStartAngle = atan2(loc.y - center.y, loc.x - center.x) * 180.0 / .pi
      phase1Gesture.rotateViewInitialDegrees = store.canvasRotationDegrees
      phase1Gesture.activeTool = .rotateView
      needsDisplay = true
      return true

    default:
      return false
    }
  }

  func dragPhase1ToolGesture(_ event: NSEvent) -> Bool {
    guard let active = phase1Gesture.activeTool else { return false }
    let p = docPoint(event)
    let pt = PathPoint(p.x, p.y)
    switch active {
    case .perspectiveCrop:
      guard var quad = phase1Gesture.perspectiveOriginQuad else { return true }
      if let cornerIdx = phase1Gesture.perspectiveCornerIndex {
        var c = quad.corners
        c[cornerIdx] = pt
        quad.corners = c
        store.perspectiveCropQuad = quad
      } else if phase1Gesture.perspectiveMovingAll, let s = start {
        let dx = p.x - s.x, dy = p.y - s.y
        quad.corners = quad.corners.map { PathPoint($0.x + dx, $0.y + dy) }
        store.perspectiveCropQuad = quad
      }
      needsDisplay = true
      return true

    case .slice:
      if let s = phase1Gesture.sliceDragStart {
        let x0 = Int(min(s.x, pt.x).rounded())
        let y0 = Int(min(s.y, pt.y).rounded())
        let x1 = Int(max(s.x, pt.x).rounded())
        let y1 = Int(max(s.y, pt.y).rounded())
        store.sliceDragRect = IntRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
      }
      needsDisplay = true
      return true

    case .ruler:
      guard var m = store.rulerMeasurement else { return true }
      var target = pt
      if event.modifierFlags.contains(.shift) {
        let dx = pt.x - m.start.x, dy = pt.y - m.start.y
        let dist = hypot(dx, dy)
        let angle = (atan2(dy, dx) / (.pi / 4.0)).rounded() * (.pi / 4.0)
        target = PathPoint(m.start.x + cos(angle) * dist, m.start.y + sin(angle) * dist)
      }
      if phase1Gesture.rulerDraggingProtractor {
        m.protractorEnd = target
      } else {
        m.end = target
      }
      store.rulerMeasurement = m
      needsDisplay = true
      return true

    case .historyBrush, .artHistoryBrush:
      let tablet = event.subtype == .tabletPoint
      let pressure = tablet ? unit(event.pressure) : 1
      if store.historyStrokePoints.count < 50_000 {
        store.historyStrokePoints.append(StrokePoint(
          x: pt.x, y: pt.y, pressure: pressure,
          tiltX: tablet ? Double(event.tilt.x) * 90 : nil,
          tiltY: tablet ? Double(event.tilt.y) * 90 : nil,
          rotation: tablet ? Double(event.rotation) : nil))
      }
      needsDisplay = true
      return true

    case .rotateView:
      let loc = convert(event.locationInWindow, from: nil)
      let center = CGPoint(x: imageRect.midX, y: imageRect.midY)
      let curAngle = atan2(loc.y - center.y, loc.x - center.x) * 180.0 / .pi
      let delta = curAngle - phase1Gesture.rotateViewStartAngle
      store.setCanvasRotation(
        phase1Gesture.rotateViewInitialDegrees + delta,
        snapped: event.modifierFlags.contains(.shift))
      needsDisplay = true
      return true

    default:
      return false
    }
  }

  func endPhase1ToolGesture(_ event: NSEvent) -> Bool {
    guard let active = phase1Gesture.activeTool else { return false }
    defer {
      phase1Gesture = Phase1CanvasGestureState()
      needsDisplay = true
    }
    let p = docPoint(event)
    let pt = PathPoint(p.x, p.y)
    switch active {
    case .perspectiveCrop:
      return true

    case .slice:
      if let rect = store.sliceDragRect, rect.width >= 3, rect.height >= 3 {
        store.createUserSlice(bounds: rect)
      } else if let hit = SliceToolEngine.sliceAt(point: pt, in: store.documentSlices) {
        store.selectedSliceID = hit.id
      }
      store.sliceDragRect = nil
      return true

    case .ruler:
      return true

    case .historyBrush:
      let pts = store.historyStrokePoints
      store.historyStrokePoints = []
      store.commitHistoryBrushStroke(points: pts, artistic: false)
      return true

    case .artHistoryBrush:
      let pts = store.historyStrokePoints
      store.historyStrokePoints = []
      store.commitHistoryBrushStroke(points: pts, artistic: true)
      return true

    case .rotateView:
      return true

    default:
      return false
    }
  }

  /// Renders interactive overlays for all 9 Phase 1 tools plus the optional Canvas HUD.
  func drawPhase1ToolOverlays(in c: CGContext, imageRect r: CGRect) {
    // 1. Perspective Crop 3x3 grid + corner handles
    if store.tool == .perspectiveCrop, let quad = store.perspectiveCropQuad {
      let pts = quad.corners.map { viewPoint(CGPoint(x: $0.x, y: $0.y)) }
      c.saveGState()
      c.setStrokeColor(NSColor.systemYellow.cgColor)
      c.setLineWidth(1.5)
      c.move(to: pts[0])
      for pt in pts.dropFirst() { c.addLine(to: pt) }
      c.closePath()
      c.strokePath()
      // 3x3 internal perspective guide lines
      c.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
      c.setLineWidth(0.75)
      for i in 1...2 {
        let t = CGFloat(i) / 3.0
        let top = CGPoint(x: pts[0].x + (pts[1].x - pts[0].x) * t, y: pts[0].y + (pts[1].y - pts[0].y) * t)
        let bot = CGPoint(x: pts[3].x + (pts[2].x - pts[3].x) * t, y: pts[3].y + (pts[2].y - pts[3].y) * t)
        c.move(to: top); c.addLine(to: bot)
        let left = CGPoint(x: pts[0].x + (pts[3].x - pts[0].x) * t, y: pts[0].y + (pts[3].y - pts[0].y) * t)
        let right = CGPoint(x: pts[1].x + (pts[2].x - pts[1].x) * t, y: pts[1].y + (pts[2].y - pts[1].y) * t)
        c.move(to: left); c.addLine(to: right)
      }
      c.strokePath()
      // Corner handles
      for pt in pts {
        let box = CGRect(x: pt.x - 4.5, y: pt.y - 4.5, width: 9, height: 9)
        c.setFillColor(NSColor.white.cgColor)
        c.fill(box)
        c.setStrokeColor(NSColor.black.cgColor)
        c.setLineWidth(1.2)
        c.stroke(box)
      }
      c.restoreGState()
    }

    // 2. Slice drag preview & active slice highlight
    if let rect = store.sliceDragRect, rect.width > 0, rect.height > 0 {
      let tl = viewPoint(CGPoint(x: rect.x, y: rect.y))
      let br = viewPoint(CGPoint(x: rect.x + rect.width, y: rect.y + rect.height))
      let box = CGRect(x: tl.x, y: tl.y, width: br.x - tl.x, height: br.y - tl.y)
      c.saveGState()
      c.setStrokeColor(NSColor.systemBlue.cgColor)
      c.setLineDash(phase: 0, lengths: [4, 3])
      c.setLineWidth(1.5)
      c.stroke(box)
      c.restoreGState()
    }
    if let selID = store.selectedSliceID, let sel = store.documentSlices.first(where: { $0.id == selID }),
       store.viewOverlays.extrasVisible && store.viewOverlays.slices {
      let tl = viewPoint(CGPoint(x: sel.bounds.x, y: sel.bounds.y))
      let br = viewPoint(CGPoint(x: sel.bounds.x + sel.bounds.width, y: sel.bounds.y + sel.bounds.height))
      let box = CGRect(x: tl.x, y: tl.y, width: br.x - tl.x, height: br.y - tl.y)
      c.saveGState()
      c.setStrokeColor(NSColor.systemOrange.cgColor)
      c.setLineWidth(2)
      c.stroke(box)
      c.restoreGState()
    }

    // 3. Color Sampler pins (#1..#10)
    if store.viewOverlays.extrasVisible && !store.colorSamplers.isEmpty {
      let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .bold),
        .foregroundColor: NSColor.white,
      ]
      c.saveGState()
      for s in store.colorSamplers {
        let vp = viewPoint(CGPoint(x: s.x, y: s.y))
        c.setStrokeColor(NSColor.black.cgColor)
        c.setLineWidth(2.4)
        c.strokeEllipse(in: CGRect(x: vp.x - 5, y: vp.y - 5, width: 10, height: 10))
        c.setStrokeColor(NSColor.white.cgColor)
        c.setLineWidth(1.2)
        c.strokeEllipse(in: CGRect(x: vp.x - 5, y: vp.y - 5, width: 10, height: 10))
        c.move(to: CGPoint(x: vp.x - 8, y: vp.y)); c.addLine(to: CGPoint(x: vp.x + 8, y: vp.y))
        c.move(to: CGPoint(x: vp.x, y: vp.y - 8)); c.addLine(to: CGPoint(x: vp.x, y: vp.y + 8))
        c.strokePath()
        let badge = CGRect(x: vp.x + 6, y: vp.y + 4, width: 16, height: 13)
        c.setFillColor(NSColor.black.withAlphaComponent(0.75).cgColor)
        c.fill(badge)
        NSString(string: "#\(s.number)").draw(at: CGPoint(x: badge.minX + 2, y: badge.minY + 1), withAttributes: attrs)
      }
      c.restoreGState()
    }

    // 4. Ruler Measurement line & Protractor arm
    if let m = store.rulerMeasurement {
      let a = viewPoint(CGPoint(x: m.start.x, y: m.start.y))
      let b = viewPoint(CGPoint(x: m.end.x, y: m.end.y))
      c.saveGState()
      c.setStrokeColor(NSColor.black.withAlphaComponent(0.7).cgColor)
      c.setLineWidth(2.6)
      c.move(to: a); c.addLine(to: b); c.strokePath()
      c.setStrokeColor(NSColor.systemCyan.cgColor)
      c.setLineWidth(1.3)
      c.move(to: a); c.addLine(to: b); c.strokePath()
      for pt in [a, b] {
        c.move(to: CGPoint(x: pt.x - 5, y: pt.y)); c.addLine(to: CGPoint(x: pt.x + 5, y: pt.y))
        c.move(to: CGPoint(x: pt.x, y: pt.y - 5)); c.addLine(to: CGPoint(x: pt.x, y: pt.y + 5))
        c.strokePath()
      }
      if let pEnd = m.protractorEnd {
        let p2 = viewPoint(CGPoint(x: pEnd.x, y: pEnd.y))
        c.setStrokeColor(NSColor.systemYellow.cgColor)
        c.move(to: a); c.addLine(to: p2); c.strokePath()
      }
      let dist = m.logicalDistance(scale: store.measurementScale)
      let text = String(format: "%.1f %@ · %.1f°", dist, store.measurementScale.logicalUnits, m.angleDegrees)
      let mid = CGPoint(x: (a.x + b.x) * 0.5 + 8, y: (a.y + b.y) * 0.5 - 10)
      let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
        .foregroundColor: NSColor.white,
      ]
      let sz = NSString(string: text).size(withAttributes: attrs)
      c.setFillColor(NSColor.black.withAlphaComponent(0.75).cgColor)
      c.fill(CGRect(x: mid.x - 4, y: mid.y - 2, width: sz.width + 8, height: sz.height + 4))
      NSString(string: text).draw(at: mid, withAttributes: attrs)
      c.restoreGState()
    }

    // 5. Count Tool multi-group markers
    if store.viewOverlays.extrasVisible && store.viewOverlays.count {
      c.saveGState()
      for group in store.countGroups where group.visible {
        let col = NSColor(srgbRed: CGFloat(group.color.r), green: CGFloat(group.color.g), blue: CGFloat(group.color.b), alpha: 1)
        let rad = CGFloat(max(3, group.markerSize))
        let attrs: [NSAttributedString.Key: Any] = [
          .font: NSFont.monospacedDigitSystemFont(ofSize: CGFloat(max(8, min(28, group.labelSize))), weight: .bold),
          .foregroundColor: col,
        ]
        for m in group.markers {
          let vp = viewPoint(CGPoint(x: m.x, y: m.y))
          c.setFillColor(col.cgColor)
          c.fillEllipse(in: CGRect(x: vp.x - rad, y: vp.y - rad, width: rad * 2, height: rad * 2))
          c.setStrokeColor(NSColor.white.cgColor)
          c.setLineWidth(1)
          c.strokeEllipse(in: CGRect(x: vp.x - rad, y: vp.y - rad, width: rad * 2, height: rad * 2))
          NSString(string: "\(m.number)").draw(at: CGPoint(x: vp.x + rad + 3, y: vp.y - rad), withAttributes: attrs)
        }
      }
      c.restoreGState()
    }

    // 6. History / Art History live stroke preview
    if !store.historyStrokePoints.isEmpty {
      c.saveGState()
      c.setStrokeColor(NSColor.systemPurple.withAlphaComponent(0.8).cgColor)
      c.setLineWidth(max(1.5, CGFloat(store.brush.size) * scale * 0.25))
      c.setLineCap(.round)
      c.setLineJoin(.round)
      for (idx, pt) in store.historyStrokePoints.enumerated() {
        let vp = viewPoint(CGPoint(x: pt.x, y: pt.y))
        if idx == 0 { c.move(to: vp) } else { c.addLine(to: vp) }
      }
      c.strokePath()
      c.restoreGState()
    }

    // 7. Type Mask red Quick-Mask preview banner
    if store.tool == .typeMask, store.typeMaskEditing, let origin = store.typeMaskOrigin {
      let vp = viewPoint(CGPoint(x: origin.x, y: origin.y))
      c.saveGState()
      c.setFillColor(NSColor.systemRed.withAlphaComponent(0.28).cgColor)
      c.fill(r)
      let previewFont = NSFont(name: store.fontName, size: max(10, CGFloat(store.fontSize) * scale))
        ?? NSFont.systemFont(ofSize: max(10, CGFloat(store.fontSize) * scale))
      let attrs: [NSAttributedString.Key: Any] = [
        .font: previewFont,
        .foregroundColor: NSColor.white,
      ]
      NSString(string: store.typeMaskText).draw(at: vp, withAttributes: attrs)
      c.restoreGState()
    }

    // 8. Rotate View compass rose HUD
    if store.tool == .rotateView || abs(store.canvasRotationDegrees) > 0.05 {
      if store.tool == .rotateView {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        c.saveGState()
        c.setFillColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        c.fillEllipse(in: CGRect(x: center.x - 28, y: center.y - 28, width: 56, height: 56))
        c.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
        c.setLineWidth(1.5)
        c.strokeEllipse(in: CGRect(x: center.x - 28, y: center.y - 28, width: 56, height: 56))
        let rad = CGFloat(store.canvasRotationDegrees - 90) * .pi / 180.0
        let tip = CGPoint(x: center.x + cos(rad) * 22, y: center.y + sin(rad) * 22)
        c.setStrokeColor(NSColor.systemRed.cgColor)
        c.setLineWidth(2.5)
        c.move(to: center); c.addLine(to: tip); c.strokePath()
        let label = String(format: "%.1f°", store.canvasRotationDegrees)
        let attrs: [NSAttributedString.Key: Any] = [
          .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
          .foregroundColor: NSColor.white,
        ]
        NSString(string: label).draw(at: CGPoint(x: center.x - 16, y: center.y + 32), withAttributes: attrs)
        c.restoreGState()
      }
    }

    // 9. Window > Canvas HUD overlay
    if store.showCanvasHUD {
      let ptText = cursorDocumentPoint.map { String(format: "X: %.0f  Y: %.0f", $0.x, $0.y) } ?? "X: —  Y: —"
      let hudText = "\(store.selectedTool.title)  ·  \(ptText)  ·  Zoom: \(Int((store.effectiveZoom * 100).rounded()))%  ·  Rot: \(String(format: "%.0f°", store.canvasRotationDegrees))"
      let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white,
      ]
      let sz = NSString(string: hudText).size(withAttributes: attrs)
      let hudRect = CGRect(x: bounds.width - sz.width - 24, y: bounds.height - sz.height - 20, width: sz.width + 16, height: sz.height + 10)
      c.saveGState()
      let path = CGPath(roundedRect: hudRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
      c.addPath(path)
      c.setFillColor(NSColor.black.withAlphaComponent(0.72).cgColor)
      c.fillPath()
      NSString(string: hudText).draw(at: CGPoint(x: hudRect.minX + 8, y: hudRect.minY + 5), withAttributes: attrs)
      c.restoreGState()
    }
  }
}

// MARK: - SwiftUI Options Bar Views for All 9 Phase 1 Tools

struct Phase1ToolOptionsView: View {
  @Bindable var store: EditorStore
  @State private var divideRows = 2
  @State private var divideCols = 2

  var body: some View {
    HStack(spacing: 10) {
      switch store.tool {
      case .perspectiveCrop:
        Text("W:")
        TextField("Auto", text: $store.perspectiveCropWidth).textFieldStyle(.roundedBorder).frame(width: 52)
        Text("H:")
        TextField("Auto", text: $store.perspectiveCropHeight).textFieldStyle(.roundedBorder).frame(width: 52)
        Text("Res:")
        TextField("ppi", text: $store.perspectiveCropResolution).textFieldStyle(.roundedBorder).frame(width: 46)
        Button("Reset") { store.resetPerspectiveCropQuad() }.controlSize(.small)
        Button("Cancel") { store.cancelPerspectiveCrop() }.controlSize(.small)
          .disabled(store.perspectiveCropQuad == nil)
        Button("Commit") { store.commitPerspectiveCrop() }.controlSize(.small)
          .buttonStyle(.borderedProminent)
          .disabled(store.perspectiveCropQuad == nil)

      case .slice:
        Text("Slices: \(store.documentSlices.count)").foregroundStyle(.secondary)
        Toggle("Lock", isOn: $store.slicesLocked).toggleStyle(.checkbox).controlSize(.mini)
        Button("Divide 2×2") { store.divideSelectedSlice(rows: 2, columns: 2) }
          .controlSize(.small).disabled(store.selectedSliceID == nil || store.slicesLocked)
        Button("Delete Slice") { store.deleteSelectedSlice() }
          .controlSize(.small).disabled(store.selectedSliceID == nil || store.slicesLocked)
        Button("Clear All") { store.clearSlices() }
          .controlSize(.small).disabled(store.documentSlices.isEmpty || store.slicesLocked)
        Button("Export Slices…") {
          let panel = NSOpenPanel()
          panel.canChooseDirectories = true
          panel.canChooseFiles = false
          panel.canCreateDirectories = true
          panel.prompt = "Export Slices"
          if panel.runModal() == .OK, let dir = panel.url {
            store.exportSlicesToDirectory(dir)
          }
        }.controlSize(.small).disabled(store.documentSlices.isEmpty)

      case .colorSampler:
        Picker("Sample Size:", selection: $store.colorSamplerSize) {
          Text("Point Sample").tag(1)
          Text("3 by 3 Average").tag(3)
          Text("5 by 5 Average").tag(5)
          Text("11 by 11 Average").tag(11)
        }.frame(width: 155).controlSize(.small)
        Text("Samplers: \(store.colorSamplers.count)/\(ColorSamplerEngine.maxSamplers)").foregroundStyle(.secondary)
        Button("Clear All") { store.clearColorSamplers() }
          .controlSize(.small).disabled(store.colorSamplers.isEmpty)
        if let last = store.colorSamplers.last {
          let r = store.colorSamplerReadout(for: last)
          Text("#\(last.number): RGB(\(r.r8),\(r.g8),\(r.b8)) \(r.hex)").font(.caption.monospacedDigit())
        }

      case .ruler:
        if let m = store.rulerMeasurement {
          let dist = m.logicalDistance(scale: store.measurementScale)
          Text(String(format: "X:%.0f Y:%.0f W:%.0f H:%.0f A:%.1f° L1:%.1f %@",
                      m.start.x, m.start.y, abs(m.dx), abs(m.dy), m.angleDegrees, dist, store.measurementScale.logicalUnits))
            .font(.caption.monospacedDigit())
          if let pa = m.protractorAngleDegrees {
            Text(String(format: "∠%.1f°", pa)).font(.caption.monospacedDigit()).foregroundStyle(.yellow)
          }
        } else {
          Text("Drag on canvas to measure · ⌥ Drag for protractor").foregroundStyle(.secondary)
        }
        Button("Straighten Layer") { store.straightenLayerFromRuler() }
          .controlSize(.small).disabled(store.rulerMeasurement == nil)
        Button("Clear") { store.clearRulerMeasurement() }
          .controlSize(.small).disabled(store.rulerMeasurement == nil)

      case .count:
        Picker("Count Group:", selection: Binding(
          get: { store.countGroups.indices.contains(store.activeCountGroupIndex) ? store.countGroups[store.activeCountGroupIndex].id : UUID() },
          set: { store.activeCountGroupID = $0 }
        )) {
          ForEach(store.countGroups) { g in
            Text("\(g.name) (\(g.markers.count))").tag(g.id)
          }
        }.frame(width: 170).controlSize(.small)
        Button("New Group") { store.addCountGroup() }.controlSize(.small)
        Button("Clear") { store.clearActiveCountGroup() }.controlSize(.small)
        Button("Delete Group") { store.deleteActiveCountGroup() }
          .controlSize(.small).disabled(store.countGroups.count <= 1)
        Text("Click to count · ⌥ Click to remove").foregroundStyle(.secondary)

      case .historyBrush, .artHistoryBrush:
        Text("Size:")
        TextField("Size", value: $store.brush.size, format: .number.precision(.fractionLength(0)))
          .textFieldStyle(.roundedBorder).frame(width: 44)
        Text("Opacity:")
        TextField("Opacity", value: Binding(
          get: { Double(store.brush.opacity * 100) },
          set: { store.brush.opacity = Float(min(100, max(1, $0)) / 100) }
        ), format: .number.precision(.fractionLength(0)))
          .textFieldStyle(.roundedBorder).frame(width: 42)
        Picker("Mode:", selection: $store.historyBrushBlendMode) {
          ForEach([PhotoCraftCore.BlendMode.normal, .multiply, .screen, .overlay, .darken, .lighten, .color], id: \.self) {
            Text($0.rawValue).tag($0)
          }
        }.frame(width: 110).controlSize(.small)
        if store.tool == .artHistoryBrush {
          Picker("Style:", selection: $store.artHistoryOptions.style) {
            ForEach(ArtHistoryStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }.frame(width: 120).controlSize(.small)
          Text("Area:")
          TextField("Area", value: $store.artHistoryOptions.area, format: .number.precision(.fractionLength(0)))
            .textFieldStyle(.roundedBorder).frame(width: 44)
          Text("Tol:")
          TextField("Tol", value: $store.artHistoryOptions.tolerance, format: .number.precision(.fractionLength(0)))
            .textFieldStyle(.roundedBorder).frame(width: 40)
        }
        let srcLabel = store.historyStateLabels.indices.contains(store.historyBrushSourceIndex)
          ? store.historyStateLabels[store.historyBrushSourceIndex] : "Earliest"
        Text("Source: \(srcLabel)").font(.caption).foregroundStyle(.secondary).lineLimit(1)

      case .typeMask:
        Picker("Orientation", selection: $store.typeMaskOrientation) {
          ForEach(TypeMaskOrientation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.labelsHidden().frame(width: 150).controlSize(.small)
        TextField("Mask text…", text: $store.typeMaskText).textFieldStyle(.roundedBorder).frame(width: 140)
        Text("Size:")
        TextField("Size", value: $store.fontSize, format: .number.precision(.fractionLength(0)))
          .textFieldStyle(.roundedBorder).frame(width: 44)
        Button("Commit Selection") { store.commitTypeMask() }
          .controlSize(.small).buttonStyle(.borderedProminent)
        if store.typeMaskEditing {
          Button("Cancel") { store.cancelTypeMask() }.controlSize(.small)
        }

      case .rotateView:
        Text("Rotation Angle:")
        TextField("Angle", value: Binding(
          get: { store.canvasRotationDegrees },
          set: { store.setCanvasRotation($0) }
        ), format: .number.precision(.fractionLength(1)))
          .textFieldStyle(.roundedBorder).frame(width: 56)
        Text("°")
        Button("Reset View") { store.resetCanvasRotation() }.controlSize(.small)
        Text("Drag to rotate · ⇧ Snap 15°").foregroundStyle(.secondary)

      default:
        EmptyView()
      }
    }
  }
}
