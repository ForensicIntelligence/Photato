import PhotoCraftCore
import XCTest
@testable import PhotoCraftImaging

final class RawBrushMaskTests: XCTestCase {
  func testOrderedFlowDensityAndEraseShareSquarePixelCoverage() throws {
    let middle = PathPoint(0.5, 0.5)
    let paint = try RawBrushMask.Stroke(radius: 0.2, centerWeight: 1, flow: 0.5, density: 0.75,
      dabs: Array(repeating: .init(point: middle), count: 2))
    let erase = try RawBrushMask.Stroke(radius: 0.04, centerWeight: 1, flow: 0.5, density: 0,
      dabs: [.init(point: middle)])
    var disabled = try RawBrushMask.Stroke(radius: 0.2, centerWeight: 1, flow: 1, density: 1,
      dabs: [.init(point: middle)])
    disabled.enabled = false
    let brush = try RawBrushMask(strokes: [paint, erase, disabled])
    let sensor = CGSize(width: 200, height: 100)
    let group = RawLocalMask(name: "Brush", full: PathPoint(0, 0), zero: PathPoint(1, 1), brush: brush)
    let composite = try RawMaskCoverage(mask: group, size: sensor)
    let painted: Float = 0.75 * (1 - (8.0 / 9) * (8.0 / 9))
    XCTAssertEqual(composite.coverage(at: middle), painted * (8.0 / 9), accuracy: 0.000_001)
    XCTAssertEqual(composite.coverage(at: PathPoint(0.55, 0.5)), painted, accuracy: 0.000_001)
    XCTAssertEqual(composite.coverage(at: PathPoint(0.5, 0.6)), painted, accuracy: 0.000_001)
    XCTAssertEqual(composite.coverage(at: PathPoint(0.75, 0.5)), 0)

    let turn = Transform2D(a: 0, b: 1, c: -1, d: 0, tx: 1)
    let shifted = try brush.transformed(turn, radiusScale: 2)
    let turned = RawBrushCoverage(shifted, size: CGSize(width: 100, height: 200))
    XCTAssertEqual(turned.coverage(at: PathPoint(0.5, 0.55)), painted, accuracy: 0.000_001)
    XCTAssertThrowsError(try RawBrushMask(strokes: [paint, paint]))
    XCTAssertThrowsError(try RawBrushMask.Stroke(radius: .infinity, centerWeight: 1, flow: 1,
      density: 1, dabs: [.init(point: middle)]))
  }

  func testAutoMaskRetainsSimilarChromaAndRejectsDistantLightness() throws {
    let selected = SIMD3<Float>(0.5, -0.1, 0.05)
    let sameTone = SIMD3<Float>(0.5, -0.1, 0.11)
    let brighter = SIMD3<Float>(0.75, -0.1, 0.05)
    let raw = try CameraRawScalarPlane(width: 60, height: 10, values: { index in selected[index % 3] })
    let colors = try RawColorSamplePlane(samples: raw)
    let center = PathPoint(0.5, 0.5)
    let stroke = try RawBrushMask.Stroke(radius: 0.4, centerWeight: 1, flow: 1, density: 1,
      dabs: [.init(point: center, samplesColor: true)])
    let brush = try RawBrushMask(strokes: [stroke])
    let coverage = RawBrushCoverage(brush, size: CGSize(width: 20, height: 10), colors: colors)
    XCTAssertEqual(coverage.coverage(at: center, color: selected), 1)
    XCTAssertGreaterThan(coverage.coverage(at: center, color: sameTone), 0.99)
    XCTAssertLessThan(coverage.coverage(at: center, color: brighter), 0.001)
  }

  func testBrushXMPPaintEraseAndColorDabsSurviveEditedRecipe() throws {
    let center = PathPoint(0.35, 0.6)
    let paint = try RawBrushMask.Stroke(radius: 0.259377, centerWeight: 0.16214, flow: 1, density: 0.3,
      dabs: [.init(point: center, samplesColor: true), .init(point: PathPoint(0.401875, 0.6))])
    let erase = try RawBrushMask.Stroke(radius: 0.049973, centerWeight: 1, flow: 0.5, density: 0,
      dabs: [.init(point: center)])
    let brush = try RawBrushMask(strokes: [paint, erase])
    var mask = RawLocalMask(name: "Portrait brush", gradientName: "Brush 1", full: PathPoint(0, 0),
      zero: PathPoint(1, 1), adjustments: ["exposure": -1], brush: brush)
    var settings = RawDevelopment()
    settings.localMasks = [mask]
    let original = try CameraRawXMP.write(settings)
    let tags = String(decoding: original, as: UTF8.self)
    for field in ["Mask/Aggregate", "Mask/Paint", "crs:Dabs", "h 0.1621", "f 0.5000", "M 0.35 0.6"] {
      XCTAssertTrue(tags.contains(field), field)
    }
    let decoded = try CameraRawXMP.read(original, into: RawDevelopment())
    XCTAssertEqual(decoded.localMasks, [mask])

    settings.localMasks?[0].name = "Revised brush"
    mask.name = "Revised brush"
    let revised = try CameraRawXMP.write(settings, replacing: original)
    XCTAssertEqual(try CameraRawXMP.read(revised, into: RawDevelopment()).localMasks, [mask])
    let unknown = Data(tags.replacingOccurrences(of: "M 0.35 0.6", with: "z 0.35 0.6").utf8)
    XCTAssertEqual(try CameraRawXMP.read(unknown, into: RawDevelopment()).localMasks, [])
  }
}
