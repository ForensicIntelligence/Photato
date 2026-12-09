import CoreGraphics
import Foundation
import XCTest
@testable import PhotoCraftCore
@testable import PhotoCraftImaging

final class Phase1ImagingTests: XCTestCase {
  func testTypeMaskRasterizerHorizontalVerticalAndSelectionModes() throws {
    let doc = try CraftDocument(width: 240, height: 120, depth: .u8, name: "TypeMask")
    let horiz = try TypeMaskRasterizer.applyTypeMask(
      to: doc, text: "HI", fontName: "HelveticaNeue-Bold", fontSize: 64,
      origin: PathPoint(16, 16), orientation: .horizontal, mode: .replace)
    XCTAssertNotNil(horiz.selection)
    XCTAssertNotNil(horiz.selectionMask)

    // Subtracting the same mask clears the selection
    let cleared = try TypeMaskRasterizer.applyTypeMask(
      to: horiz, text: "HI", fontName: "HelveticaNeue-Bold", fontSize: 64,
      origin: PathPoint(16, 16), orientation: .horizontal, mode: .subtract)
    XCTAssertNil(cleared.selection)

    let vert = try TypeMaskRasterizer.applyTypeMask(
      to: doc, text: "AB", fontName: "HelveticaNeue", fontSize: 36,
      origin: PathPoint(80, 12), orientation: .vertical, mode: .replace)
    XCTAssertNotNil(vert.selection)
  }

  func testFontMatcherEngineReturnsRankedCandidates() throws {
    let doc = try CraftDocument(width: 120, height: 60, depth: .u8, name: "MatchFont")
    let fonts = ["HelveticaNeue", "HelveticaNeue-Bold", "Georgia", "Courier", "Avenir-Heavy"]
    let matches = try FontMatcherEngine.matchFonts(in: doc, availableFonts: fonts, limit: 5)
    XCTAssertEqual(matches.count, 5)
    XCTAssertGreaterThanOrEqual(matches[0].score, matches.last!.score)
  }

  func testPDFPresentationExporterWritesValidMultiPagePDF() throws {
    let d1 = try CraftDocument(width: 64, height: 48, depth: .u8, name: "Slide1")
    let d2 = try CraftDocument(width: 64, height: 48, depth: .u8, name: "Slide2")
    let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("photato-pres-\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: outURL) }

    try PDFPresentationExporter.export(
      documents: [d1, d2], to: outURL,
      options: PDFPresentationOptions(includeFilename: true))
    let pdf = try XCTUnwrap(CGPDFDocument(outURL as CFURL))
    XCTAssertEqual(pdf.numberOfPages, 2)
  }

  func testSliceAssetExporterWritesCroppedPNGs() throws {
    let doc = try CraftDocument(width: 80, height: 60, depth: .u8, name: "SlicesDoc")
    let slices = [
      DocumentSlice(name: "Header", bounds: IntRect(x: 0, y: 0, width: 80, height: 20)),
      DocumentSlice(name: "Body", bounds: IntRect(x: 0, y: 20, width: 80, height: 40)),
    ]
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("photato-slices-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let urls = try SliceAssetExporter.exportSlices(from: doc, slices: slices, to: dir)
    XCTAssertEqual(urls.count, 2)
    for url in urls {
      XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }
  }
}
