import Foundation
import PhotoCraftCore
import XCTest

@testable import PhotoCraftImaging

final class RGB32EditingPreviewTests: XCTestCase {
  private let arithmetics = RGB32NormalRenderer.Arithmetic.allCases

  func testObservedRoundingCompositesReplacedPixelsInDenseAndPagedPreviews() throws {
    for size in [48, 300_000] {
      let area = IntRect(x: size - 45, y: size - 41, width: 31, height: 27)
      let (source, patch) = try input(size: size, region: area)
      var edited = source
      guard case .raster(var layer) = source.layers[1].content else {
        return XCTFail("Expected a Normal raster")
      }
      for y in 0..<area.height {
        for x in 0..<area.width {
          layer.setLinearPixel(x: area.x + x, y: area.y + y, patch.linearPixel(x: x, y: y))
        }
      }
      edited.layers[1].content = .raster(layer)
      var previous: Data?
      for arithmetic in arithmetics {
        var previewSource = source
        set(arithmetic, in: &previewSource)
        set(arithmetic, in: &edited)
        XCTAssertTrue(RasterStackPreview.supports(previewSource))
        let preview = try XCTUnwrap(RasterStackPreview.composite(previewSource, region: area,
          replacing: source.layers[1].id, with: patch))
        let committed = try Renderer.composite(edited, region: area).cropped(to: area)
        let fullSparse = try XCTUnwrap(SparseCanvasRenderer.composite(edited)).cropped(to: area)
        XCTAssertEqual(try bytes(preview), try bytes(committed), "\(size), \(arithmetic)")
        XCTAssertEqual(try bytes(fullSparse), try bytes(committed), "\(size), \(arithmetic)")
        if let previous { XCTAssertNotEqual(previous, try bytes(committed)) }
        previous = try bytes(committed)
      }
    }
  }

  func testObservedRoundingIsRetainedWhenLayerMovesIntoPassThroughGroup() throws {
    let area = IntRect(x: 3, y: 7, width: 31, height: 27)
    let (source, patch) = try input(size: 48, region: area)
    var previous: Data?
    for arithmetic in arithmetics {
      var document = source
      set(arithmetic, in: &document)
      let flat = try XCTUnwrap(RasterStackPreview.composite(document, region: area,
        replacing: document.layers[1].id, with: patch))
      let group = Layer(name: "Pass Through", content: .group(.init(passThrough: true)))
      document.layers[1].parentID = group.id
      document.layers.insert(group, at: 1)
      XCTAssertTrue(RasterStackPreview.supports(document))
      let grouped = try XCTUnwrap(RasterStackPreview.composite(document, region: area,
        replacing: source.layers[1].id, with: patch))
      XCTAssertEqual(try bytes(grouped), try bytes(flat), "\(arithmetic)")
      if let previous { XCTAssertNotEqual(previous, try bytes(grouped)) }
      previous = try bytes(grouped)
    }
  }

  private func input(size: Int, region: IntRect) throws -> (CraftDocument, Surface) {
    var document = try CraftDocument(width: size, height: size, depth: .f32)
    let backdrop = try Surface(width: size, height: size, depth: .f32, fill: Pixel(0.3391, 0.9213, -0.3187, 0.56),
      colorEncoding: .linearRGB)
    let foreground = try Surface(width: size, height: size, depth: .f32, fill: Pixel(0.9402, -0.3123, 1.1592, 0.73),
      colorEncoding: .linearRGB)
    document.layers = [Layer(name: "Backdrop", content: .raster(backdrop)),
      Layer(name: "Foreground", content: .raster(foreground))]
    document.layers[1].opacity = Float(147) / 255
    document.activeLayerID = document.layers[1].id
    var patch = try foreground.cropped(to: region)
    for y in 0..<region.height {
      for x in 0..<region.width {
        let amount = Float(1 + (x * 17 + y * 79) % 239) / 239
        patch.setLinearPixel(x: x, y: y, Pixel(amount * 2.4, amount - 0.3, 2.5 - amount, amount))
      }
    }
    return (document, patch)
  }

  private func set(_ arithmetic: RGB32NormalRenderer.Arithmetic, in document: inout CraftDocument) {
    document.sourceMetadata = [RGB32NormalRenderer.Arithmetic.metadataKey: Data([arithmetic.rawValue])]
  }

  private func bytes(_ surface: Surface) throws -> Data {
    try surface.rgbaData(depth: .f32, colorEncoding: .linearRGB)
  }
}
