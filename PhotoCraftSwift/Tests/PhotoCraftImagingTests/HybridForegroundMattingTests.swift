import Foundation
import PhotoCraftCore
import PhotoCraftImaging
import XCTest

final class HybridForegroundMattingTests: XCTestCase {
  func testUniformBackdropRemovesOuterAndLetterCounterWhileProtectingVisionEye() throws {
    // 160x100 white canvas with:
    // - A blue "O"-shaped letter on the left (x: 15..65, y: 20..80) with a pure white counter hole (x: 30..50, y: 35..65)
    // - A brown mascot head on the right (x: 90..145, y: 20..80) with a white eye (x: 110..125, y: 40..55)
    // Vision instance mask marks ONLY the mascot (simulating Apple Vision lifting Bigfoot and ignoring "BigAlgo!").
    let w = 160, h = 100
    var rgba = [UInt8](repeating: 255, count: w * h * 4)
    var visionInst = [Float](repeating: 0, count: w * h)

    func fillRect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) {
      for y in y0..<y1 {
        for x in x0..<x1 {
          let i = (y * w + x) * 4
          rgba[i] = r; rgba[i + 1] = g; rgba[i + 2] = b; rgba[i + 3] = 255
        }
      }
    }

    // Blue letter "O" + white interior counter
    fillRect(15, 20, 65, 80, 26, 48, 120)
    fillRect(30, 35, 50, 65, 255, 255, 255)

    // Brown mascot + white eye (Vision covers entire mascot including eye)
    fillRect(90, 20, 145, 80, 110, 65, 35)
    fillRect(110, 40, 125, 55, 255, 255, 255)
    for y in 20..<80 {
      for x in 90..<145 {
        visionInst[y * w + x] = 0.98
      }
    }

    let mask = try XCTUnwrap(
      VisionForegroundDetector.uniformBackdropMatte(
        rgbaBytes: rgba,
        width: w,
        height: h,
        bgColor: (255, 255, 255),
        visionInstance: visionInst
      )
    )

    // 1. Outer white corner must be completely removed
    XCTAssertEqual(mask[2 * w + 2], 0, accuracy: 0.01)
    // 2. Blue letter stroke must be completely preserved (1.0)
    XCTAssertEqual(mask[25 * w + 20], 1, accuracy: 0.01)
    // 3. Pure white counter inside the blue "O" must be punched out (0.0)
    XCTAssertEqual(mask[50 * w + 40], 0, accuracy: 0.01)
    // 4. Brown mascot must be preserved (1.0)
    XCTAssertEqual(mask[30 * w + 100], 1, accuracy: 0.01)
    // 5. White eye inside Vision-detected mascot MUST remain protected (1.0)
    XCTAssertEqual(mask[47 * w + 117], 1, accuracy: 0.01)
  }

  func testUniformBackdropReturnsNilOnSolidBlankCanvas() {
    let w = 64, h = 64
    let rgba = [UInt8](repeating: 255, count: w * h * 4)
    let vision = [Float](repeating: 0, count: w * h)
    let mask = VisionForegroundDetector.uniformBackdropMatte(
      rgbaBytes: rgba,
      width: w,
      height: h,
      bgColor: (255, 255, 255),
      visionInstance: vision
    )
    XCTAssertNil(mask)
  }
}
