import Foundation
import XCTest
@testable import PhotoCraftCore

final class Phase1CoreTests: XCTestCase {
  func testPerspectiveCropHomographyAndRectification() throws {
    var src = try Surface(width: 40, height: 40, depth: .u8, fill: .black)
    for y in 10..<30 {
      for x in 10..<30 {
        src.setPixel(x: x, y: y, Pixel(1, 0, 0, 1))
      }
    }
    let quad = PerspectiveCropQuad(
      topLeft: PathPoint(10, 10),
      topRight: PathPoint(30, 10),
      bottomRight: PathPoint(30, 30),
      bottomLeft: PathPoint(10, 30))
    try quad.validate()
    XCTAssertEqual(quad.naturalWidth, 20)
    XCTAssertEqual(quad.naturalHeight, 20)
    let rectified = try PerspectiveCropEngine.rectifySurface(src, quad: quad)
    XCTAssertEqual(rectified.width, 20)
    XCTAssertEqual(rectified.height, 20)
    let center = rectified.pixel(x: 10, y: 10)
    XCTAssertGreaterThan(center.r, 0.95)
    XCTAssertLessThan(center.g, 0.05)

    // Non-convex bowtie quad must fail validation
    let bowtie = PerspectiveCropQuad(
      topLeft: PathPoint(0, 0),
      topRight: PathPoint(20, 20),
      bottomRight: PathPoint(20, 0),
      bottomLeft: PathPoint(0, 20))
    XCTAssertThrowsError(try bowtie.validate())
  }

  func testSliceToolDivideHitTestAndCrop() throws {
    let slice = DocumentSlice(name: "Hero", bounds: IntRect(x: 10, y: 20, width: 40, height: 20))
    XCTAssertEqual(SliceToolEngine.sliceAt(point: PathPoint(25, 30), in: [slice])?.id, slice.id)
    XCTAssertNil(SliceToolEngine.sliceAt(point: PathPoint(5, 5), in: [slice]))

    let pieces = try SliceToolEngine.divide(slice, rows: 2, columns: 2)
    XCTAssertEqual(pieces.count, 4)
    XCTAssertEqual(pieces[0].bounds, IntRect(x: 10, y: 20, width: 20, height: 10))
    XCTAssertEqual(pieces[3].bounds, IntRect(x: 30, y: 30, width: 20, height: 10))

    let surf = try Surface(width: 60, height: 60, depth: .u8, fill: Pixel(0.2, 0.6, 0.8, 1))
    let cropped = try SliceToolEngine.cropSurface(surf, to: slice)
    XCTAssertEqual(cropped.width, 40)
    XCTAssertEqual(cropped.height, 20)
  }

  func testColorSamplerLimitSamplingAndReadout() throws {
    let surf = try Surface(width: 16, height: 16, depth: .u8, fill: Pixel(1, 0, 0, 1))
    let readout = ColorSamplerEngine.sample(in: surf, at: 8, y: 8, sampleSize: 3)
    XCTAssertEqual(readout.r8, 255)
    XCTAssertEqual(readout.g8, 0)
    XCTAssertEqual(readout.b8, 0)
    XCTAssertEqual(readout.hex, "#FF0000")
    XCTAssertEqual(readout.c, 0)
    XCTAssertEqual(readout.m, 100)
    XCTAssertEqual(readout.y, 100)
    XCTAssertEqual(readout.k, 0)

    var samplers: [ColorSamplerPoint] = []
    for i in 0..<10 {
      XCTAssertNotNil(ColorSamplerEngine.addSampler(to: &samplers, at: PathPoint(Double(i), Double(i))))
    }
    XCTAssertEqual(samplers.count, 10)
    XCTAssertNil(ColorSamplerEngine.addSampler(to: &samplers, at: PathPoint(50, 50)))
    XCTAssertTrue(ColorSamplerEngine.removeNearest(in: &samplers, to: PathPoint(2, 2)))
    XCTAssertEqual(samplers.count, 9)
  }

  func testRulerMeasurementAndStraightenAngle() {
    let m = RulerMeasurement(
      start: PathPoint(0, 0),
      end: PathPoint(100, 0),
      protractorEnd: PathPoint(0, 100))
    XCTAssertEqual(m.distancePixels, 100, accuracy: 0.001)
    XCTAssertEqual(m.angleDegrees, 0, accuracy: 0.001)
    XCTAssertEqual(m.protractorAngleDegrees ?? -1, 90, accuracy: 0.01)

    let tilted = RulerMeasurement(start: PathPoint(0, 0), end: PathPoint(100, 10))
    let expected = -atan2(10.0, 100.0) * 180.0 / .pi
    XCTAssertEqual(tilted.straightenAngleDegrees, expected, accuracy: 0.01)

    let scale = MeasurementScale(pixelLength: 10, logicalLength: 1, logicalUnits: "cm")
    XCTAssertEqual(m.logicalDistance(scale: scale), 10, accuracy: 0.001)
  }

  func testCountToolGroupAddRemoveAndRenumber() {
    var group = CountToolGroup(name: "Cells")
    let m1 = group.addMarker(at: PathPoint(10, 10))
    let m2 = group.addMarker(at: PathPoint(50, 50))
    XCTAssertEqual(m1.number, 1)
    XCTAssertEqual(m2.number, 2)
    XCTAssertTrue(group.removeNearestMarker(to: PathPoint(12, 12)))
    XCTAssertEqual(group.markers.count, 1)
    XCTAssertEqual(group.markers[0].number, 1)
    group.clear()
    XCTAssertTrue(group.markers.isEmpty)
  }

  func testHistoryAndArtHistoryBrushEngines() throws {
    let originalSurf = try Surface(width: 24, height: 24, depth: .u8, fill: Pixel(0, 0.8, 0.2, 1))
    let modifiedSurf = try Surface(width: 24, height: 24, depth: .u8, fill: Pixel(1, 1, 1, 1))
    var doc = try CraftDocument(width: 24, height: 24, depth: .u8, name: "HistoryTest")
    doc.layers[0].content = .raster(modifiedSurf)
    let layerID = doc.layers[0].id

    var brush = Brush()
    brush.size = 12; brush.hardness = 1.0; brush.opacity = 1.0; brush.color = .black
    let pts = [StrokePoint(x: 12, y: 12, pressure: 1)]
    let restored = try HistoryBrushEngine.paintHistoryStroke(
      onto: doc, layerID: layerID, sourceSurface: originalSurf,
      sourceInLayerCoords: true, points: pts, brush: brush)
    guard case .raster(let outSurf) = restored.layers[0].content else { return XCTFail() }
    let center = outSurf.pixel(x: 12, y: 12)
    XCTAssertLessThan(center.r, 0.05)
    XCTAssertGreaterThan(center.g, 0.75)

    for style in ArtHistoryStyle.allCases {
      let opts = ArtHistoryBrushOptions(style: style, area: 16, tolerance: 0)
      let artDoc = try HistoryBrushEngine.paintArtHistoryStroke(
        onto: doc, layerID: layerID, sourceSurface: originalSurf,
        points: pts, brush: brush, options: opts)
      XCTAssertEqual(artDoc.layers.count, 1)
    }
  }

  func testViewRotationMath() {
    XCTAssertEqual(ViewRotationMath.normalize(370), 10, accuracy: 0.001)
    XCTAssertEqual(ViewRotationMath.normalize(-190), 170, accuracy: 0.001)
    XCTAssertEqual(ViewRotationMath.snapped(23), 30, accuracy: 0.001)
    let p = ViewRotationMath.rotate(PathPoint(10, 0), around: PathPoint(0, 0), degrees: 90)
    XCTAssertEqual(p.x, 0, accuracy: 0.001)
    XCTAssertEqual(p.y, 10, accuracy: 0.001)
  }

  func testCopyCSSAndCopySVGMarkup() throws {
    var doc = try CraftDocument(width: 200, height: 100, depth: .u8, name: "Web")
    var shapeLayer = Layer(name: "Hero Card", content: .shape(ShapeContent(kind: .ellipse, width: 80, height: 40, color: Pixel(0.2, 0.4, 0.8, 1))))
    shapeLayer.x = 12; shapeLayer.y = 24; shapeLayer.opacity = 0.8
    var style = LayerStyle()
    var effect = LayerEffect(.dropShadow)
    effect.enabled = true; effect.opacity = 0.5; effect.color = .black; effect.size = 10; effect.distance = 6; effect.angle = 90
    style.effects = [effect]
    shapeLayer.style = style
    doc.layers.append(shapeLayer)

    let css = LayerExportMarkupEngine.css(for: shapeLayer, in: doc)
    XCTAssertTrue(css.contains(".Hero_Card"))
    XCTAssertTrue(css.contains("border-radius: 50%;"))
    XCTAssertTrue(css.contains("box-shadow:"))
    XCTAssertTrue(css.contains("opacity: 0.800;"))

    let svg = LayerExportMarkupEngine.svg(for: shapeLayer, in: doc)
    XCTAssertTrue(svg.contains("<svg"))
    XCTAssertTrue(svg.contains("<ellipse"))
    XCTAssertTrue(svg.contains("</svg>"))

    let textLayer = Layer(name: "Heading", content: .text(TextContent(text: "Hello & World", fontName: "HelveticaNeue", size: 32, color: .white)))
    let textSVG = LayerExportMarkupEngine.svg(for: textLayer, in: doc)
    XCTAssertTrue(textSVG.contains("Hello &amp; World"))
  }

  func testExtendedOpenTypeDynamicTextAndDigitStyles() throws {
    var doc = try CraftDocument(width: 200, height: 100, depth: .u8, name: "Type")
    let layer = Layer(name: "Title", content: .text(TextContent(text: "Order 2026", fontName: "HelveticaNeue", size: 24, color: .white)))
    doc.layers.append(layer)

    // Toggle all 7 extended OpenType tags
    var cur = doc
    for feat in ExtendedOpenTypeFeature.allCases {
      cur = try TypeExtendedEngine.toggleOpenTypeTag(in: cur, layerID: layer.id, tag: feat.tag)
    }
    if case .text(let tc) = cur.layers.last?.content {
      XCTAssertEqual(tc.typography?.defaultStyle.fontOptions?.features.count, 7)
    } else {
      XCTFail()
    }

    // Dynamic text shapes
    for shape in DynamicTextShape.allCases {
      let shaped = try TypeExtendedEngine.applyDynamicText(in: doc, layerID: layer.id, shape: shape)
      if case .text(let tc) = shaped.layers.last?.content {
        XCTAssertNotNil(tc.typography?.geometry)
      } else {
        XCTFail()
      }
    }

    // Digit numeral conversion
    XCTAssertEqual(TypeDigitStyle.hindi.apply(to: "2026"), "٢٠٢٦")
    XCTAssertEqual(TypeDigitStyle.farsi.apply(to: "2026"), "۲۰۲۶")
  }

  func testLocalAIFiltersAndDICOMRoundTrip() throws {
    var surf = try Surface(width: 20, height: 20, depth: .u8, fill: Pixel(0.5, 0.5, 0.5, 1))
    surf.setPixel(x: 10, y: 10, Pixel(0.62, 0.44, 0.46, 1))

    let denoised = try LocalAIFilterEngine.applyAIDenoise(surf, settings: AIDenoiseSettings(strength: 0.7, preserveDetails: 0.5, colorNoiseReduction: 0.7))
    XCTAssertEqual(denoised.width, 20)
    XCTAssertLessThan(denoised.pixel(x: 10, y: 10).r, 0.60)

    let sharpened = try LocalAIFilterEngine.applyAISharpen(surf, settings: AISharpenSettings(amount: 0.8, radius: 1.0, suppressNoise: 0.1))
    XCTAssertEqual(sharpened.width, 20)

    for kind in NeuralFilterKind.allCases {
      let res = try LocalAIFilterEngine.applyNeuralFilter(surf, settings: NeuralFilterSettings(kind: kind))
      if kind == .superZoom {
        XCTAssertEqual(res.width, 40)
        XCTAssertEqual(res.height, 40)
      } else {
        XCTAssertEqual(res.width, 20)
      }
    }

    // DICOM Part 10 encode & parse round-trip
    let dicomData = DICOMParser.encodeGrayscale(surf, patientName: "TestPatient")
    let parsed = try DICOMParser.parse(dicomData)
    XCTAssertEqual(parsed.width, 20)
    XCTAssertEqual(parsed.height, 20)
    XCTAssertEqual(parsed.patientName, "TestPatient")
    XCTAssertEqual(parsed.surface.pixel(x: 0, y: 0).r, 0.5, accuracy: 0.02)
  }
}
