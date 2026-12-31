import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class PDFXPrepressExportTests: XCTestCase {
  func testPDFX1aAndPDFX4ContainRequiredPrepressMetadataAndCMYK() throws {
    let surf = try Surface(width: 16, height: 12, depth: .u8, fill: Pixel(0.85, 0.25, 0.15, 1.0))

    let x1a = try PDFXPrepressExport.export(
      surface: surf,
      options: PDFXExportOptions(
        standard: .pdfX1a2001,
        dpi: 300.0,
        bleedMillimeters: 3.0,
        outputConditionIdentifier: "CGATS TR 001",
        outputConditionInfo: "U.S. Web Coated (SWOP) v2",
        documentTitle: "Prepress X1a Unit Test"
      )
    )
    let x1aStr = try XCTUnwrap(String(data: x1a, encoding: .isoLatin1))
    XCTAssertTrue(x1aStr.hasPrefix("%PDF-1.4"))
    XCTAssertTrue(x1aStr.contains("/ColorSpace /DeviceCMYK"))
    XCTAssertTrue(x1aStr.contains("/S /GTS_PDFX"))
    XCTAssertTrue(x1aStr.contains("/GTS_PDFXVersion (PDF/X-1a:2001)"))
    XCTAssertTrue(x1aStr.contains("/TrimBox"))
    XCTAssertTrue(x1aStr.contains("/BleedBox"))
    XCTAssertTrue(x1aStr.contains("/Trapped /False"))
    XCTAssertTrue(x1aStr.contains("/DestOutputProfile 6 0 R"))
    XCTAssertTrue(x1aStr.hasSuffix("%%EOF\n"))

    let x4 = try PDFXPrepressExport.export(
      surface: surf,
      options: PDFXExportOptions(
        standard: .pdfX4,
        dpi: 300.0,
        bleedMillimeters: 3.0,
        outputConditionIdentifier: "FOGRA39",
        outputConditionInfo: "ISO Coated v2 (ECI)",
        documentTitle: "Prepress X4 Unit Test"
      )
    )
    let x4Str = try XCTUnwrap(String(data: x4, encoding: .isoLatin1))
    XCTAssertTrue(x4Str.hasPrefix("%PDF-1.6"))
    XCTAssertTrue(x4Str.contains("/GTS_PDFXVersion (PDF/X-4)"))
    XCTAssertTrue(x4Str.contains("/OutputConditionIdentifier (FOGRA39)"))
  }
}
