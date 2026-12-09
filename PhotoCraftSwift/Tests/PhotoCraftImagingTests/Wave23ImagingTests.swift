import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class Wave23ImagingTests: XCTestCase {
  func testProtanopiaAndDeuteranopiaColorBlindnessProofingShiftRedGreenWithoutMutatingAlpha() throws {
    var doc = try CraftDocument(width: 4, height: 2, depth: .u8)
    var surf = try Surface(width: 4, height: 2, depth: .u8)
    surf.setPixel(x: 0, y: 0, Pixel(1, 0, 0, 1))       // Pure red
    surf.setPixel(x: 1, y: 0, Pixel(0, 1, 0, 0.5))     // Pure green, 50% alpha
    surf.setPixel(x: 2, y: 0, Pixel(0, 0, 1, 1))       // Pure blue
    surf.setPixel(x: 3, y: 0, Pixel(0.5, 0.5, 0.5, 1)) // Neutral gray
    doc.layers[0].content = .raster(surf)

    let protSettings = ProofSettings().selectingColorBlindness(.protanopia)
    XCTAssertEqual(protSettings.device, .protanopia)
    XCTAssertFalse(protSettings.gamutWarningAvailable)
    let protOut = try SoftProof.surface(doc, settings: protSettings)
    // Pure red loses red channel dominance under protanopia (maps toward muted ochre/green-yellow)
    let protRed = protOut.pixel(x: 0, y: 0)
    XCTAssertLessThan(protRed.r, 0.7)
    XCTAssertGreaterThan(protRed.g, 0.2)
    XCTAssertEqual(protOut.pixel(x: 1, y: 0).a, 0.5, accuracy: 0.02)
    // Neutral gray stays approximately neutral
    let protGray = protOut.pixel(x: 3, y: 0)
    XCTAssertEqual(protGray.r, protGray.g, accuracy: 0.05)

    let deutSettings = ProofSettings().selectingColorBlindness(.deuteranopia)
    XCTAssertEqual(deutSettings.device, .deuteranopia)
    let deutOut = try SoftProof.surface(doc, settings: deutSettings)
    let deutRed = deutOut.pixel(x: 0, y: 0)
    XCTAssertGreaterThan(deutRed.r, protRed.r) // Deuteranopia retains more luminance in red than protanopia
    XCTAssertEqual(deutOut.pixel(x: 1, y: 0).a, 0.5, accuracy: 0.02)
  }
}
