import AppKit
import XCTest

@testable import PhotoCraft

/// XCTest constructs the principal class before running a selected test case.
@objc(PhotatoTestBootstrap)
final class PhotatoTestBootstrap: NSObject {
  override init() {
    super.init()
    MainActor.assumeIsolated {
      let controller = CraftDocumentController(workspaces: WorkspaceLibrary())
      precondition(NSDocumentController.shared === controller,
        "Photato must install its document controller before hosting test windows.")
    }
  }
}

final class NativeTestStartupTests: XCTestCase {
  @MainActor func testXCTestInstallsThePhotatoDocumentController() {
    XCTAssertTrue(NSDocumentController.shared is CraftDocumentController)
  }
}
