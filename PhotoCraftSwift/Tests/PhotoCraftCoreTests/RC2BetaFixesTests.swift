import XCTest
@testable import PhotoCraftCore

final class RC2BetaFixesTests: XCTestCase {
  func testDropShadowOverTransparentBackdropRemainsVisibleRGB8AndRGB16() throws {
    let w = 40, h = 40
    let backdrop8 = try Surface(width: w, height: h, depth: .u8, fill: .clear)
    var layer8 = try Surface(width: w, height: h, depth: .u8, fill: .clear)
    let red = Pixel(220.0 / 255.0, 40.0 / 255.0, 40.0 / 255.0, 1.0)
    for y in 12..<24 {
      for x in 12..<24 {
        layer8.setPixel(x: x, y: y, red)
      }
    }
    var ds = LayerEffect(.dropShadow)
    ds.enabled = true
    ds.opacity = 0.75
    ds.angle = 120
    ds.distance = 4
    ds.spread = 0
    ds.size = 4
    ds.color = .black
    ds.blendMode = .multiply
    ds.useGlobalLight = false

    let style = LayerStyle(effects: [ds])

    let out8 = try PhotoshopCalibratedEngine.renderLayerStyle(
      layer: layer8, over: backdrop8, style: style,
      blendInteriorAsGroup: false, layerBlendMode: .normal, layerOpacity: 1.0)
    let center8 = out8.pixel(x: 18, y: 18)
    XCTAssertGreaterThan(center8.a, 0.99, "Layer center alpha must stay opaque when Background is hidden")
    XCTAssertGreaterThan(center8.r, 0.80, "Layer center red must remain intact")
    XCTAssertLessThan(center8.g, 0.25)

    let shadow8 = out8.pixel(x: 25, y: 25)
    XCTAssertGreaterThan(shadow8.a, 0.08, "Drop shadow over transparent backdrop must have visible alpha")

    // Verify RGB16 path too
    let backdrop16 = try Surface(width: w, height: h, depth: .u16, fill: .clear)
    var layer16 = try Surface(width: w, height: h, depth: .u16, fill: .clear)
    for y in 12..<24 {
      for x in 12..<24 {
        layer16.setPixel(x: x, y: y, red)
      }
    }
    let out16 = try PhotoshopCalibratedEngine.renderLayerStyle(
      layer: layer16, over: backdrop16, style: style,
      blendInteriorAsGroup: false, layerBlendMode: .normal, layerOpacity: 1.0)
    let center16 = out16.pixel(x: 18, y: 18)
    XCTAssertGreaterThan(center16.a, 0.99, "RGB16 layer center alpha must stay opaque when Background is hidden")
    XCTAssertGreaterThan(center16.r, 0.80)
    let shadow16 = out16.pixel(x: 25, y: 25)
    XCTAssertGreaterThan(shadow16.a, 0.08, "RGB16 drop shadow over transparent backdrop must have visible alpha")
  }

  func testNativeModeColorSyncBatchConversionIsFastAndAccurate() throws {
    let w = 256, h = 256
    var src = try Surface(width: w, height: h, depth: .u8, fill: .clear)
    for y in 0..<h {
      let gf = Float(y) / 255.0
      for x in 0..<w {
        let rf = Float(x) / 255.0
        src.setPixel(x: x, y: y, Pixel(rf, gf, 0.4, 1.0))
      }
    }
    let t0 = Date()
    let cmyk = try NativeModeRaster.converting(
      src, to: .cmyk, depth: .u8, profile: nil, intent: .relativeColorimetric, sourceProfile: nil)
    let back = try cmyk.surface()
    let elapsed = Date().timeIntervalSince(t0)
    XCTAssertLessThan(elapsed, 1.5, "SIMD ColorSync CMYK round-trip on 256x256 must run well under 1.5s, took \(elapsed)s")
    let p = back.pixel(x: 128, y: 128)
    XCTAssertGreaterThan(p.a, 0.99)
    XCTAssertEqual(Double(p.r), 0.5, accuracy: 0.08)
    XCTAssertEqual(Double(p.g), 0.5, accuracy: 0.08)
  }
}
