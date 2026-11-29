import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class CameraRawHEIFTests: XCTestCase {
  private func fixture(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("Fixtures/CameraRaw/\(name).heic")
  }

  func testCameraRawHEIFRetainsFractionalRGBAndOrdinaryOpenKeepsEightBit() throws {
    let data = try Data(contentsOf: fixture("owned-heif-depth-chart"))
    let defaultOpen = try RasterIO.read(data, name: "Chart")
    let cameraRaw = try RasterIO.readHEIFForCameraRaw(data, name: "Chart")
    XCTAssertEqual(defaultOpen.depth, .u8)
    XCTAssertEqual(cameraRaw.depth, .u16)
    XCTAssertEqual(cameraRaw.width, 960)
    XCTAssertEqual(cameraRaw.height, 640)
    XCTAssertEqual(cameraRaw.sourceICC, defaultOpen.sourceICC)
    XCTAssertEqual(cameraRaw.workingICC, defaultOpen.workingICC)
    guard case .raster(let raster) = cameraRaw.layers[0].content else { return XCTFail("Expected an RGB layer.") }
    let rgb = try raster.rgbaData(depth: .u16)
    let offset = (24 * raster.width + 60) * 8
    let words = (0..<4).map { channel in
      rgb.withUnsafeBytes { UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: offset + channel * 2, as: UInt16.self)) }
    }
    XCTAssertEqual(words, [15_857, 15_541, 15_905, UInt16.max])
    let importedDepth = try CameraRawDepthIO.embedded(in: data)
    XCTAssertEqual(importedDepth.width, cameraRaw.width)
    XCTAssertEqual(importedDepth.height, cameraRaw.height)
  }

  func testCameraRawAssemblesCroppedHEIFGridWithoutLosingEitherTile() throws {
    let data = try Data(contentsOf: fixture("owned-heif-two-tile-grid"))
    let photo = try RasterIO.readHEIFForCameraRaw(data, name: "Grid")
    XCTAssertEqual(photo.width, 1887)
    XCTAssertEqual(photo.height, 640)
    XCTAssertEqual(photo.depth, .u16)
    guard case .raster(let grid) = photo.layers[0].content else { return XCTFail("Expected an RGB layer.") }
    let chartData = try Data(contentsOf: fixture("owned-heif-depth-chart"))
    let chart = try RasterIO.readHEIFForCameraRaw(chartData, name: "Chart")
    guard case .raster(let first) = chart.layers[0].content else { return XCTFail("Expected an RGB layer.") }

    XCTAssertEqual(grid.pixel(x: 60, y: 24), first.pixel(x: 60, y: 24))
    XCTAssertGreaterThan(grid.pixel(x: 94, y: 125).r, 0.5)
    XCTAssertLessThan(grid.pixel(x: 960 + 94, y: 125).r, 0.4)
    XCTAssertGreaterThan(grid.pixel(x: 960 + 104, y: 115).r, 0.5)
    XCTAssertEqual(grid.pixel(x: 1886, y: 639).a, 1)
    XCTAssertThrowsError(try RasterIO.readHEIFForCameraRaw(Data(data.prefix(24)), name: "Truncated Grid"))
  }
}
