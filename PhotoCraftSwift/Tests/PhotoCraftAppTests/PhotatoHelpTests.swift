import AppKit
import XCTest
@testable import PhotoCraft

final class PhotatoHelpTests: XCTestCase {
  @MainActor
  func testHelpLinksAndBothWelcomeRoutesResolve() throws {
    let topics = PhotatoHelpContent.topics
    let identifiers = Set(topics.map(\.id))
    XCTAssertEqual(identifiers.count, topics.count)
    XCTAssertTrue(topics.allSatisfy { !$0.steps.isEmpty && Set($0.related).isSubset(of: identifiers) })
    let lessons = Set(WorkflowGuideContent.lessons.map(\.id))
    XCTAssertTrue(Set(topics.compactMap(\.lesson)).isSubset(of: lessons))
    XCTAssertEqual(PhotatoTourRoute.switching.pages.count, 3)
    XCTAssertEqual(PhotatoTourRoute.beginner.pages.count, 5)
    for route in PhotatoTourRoute.allCases {
      XCTAssertTrue(route.pages.allSatisfy { identifiers.contains($0.topic) && !$0.instructions.isEmpty })
    }
    XCTAssertTrue(try XCTUnwrap(topics.first { $0.id == "masks" }).matches("black MASK"))
    let raw = try XCTUnwrap(topics.first { $0.id == "raw" })
    XCTAssertTrue(raw.matches("dng radial"))
    XCTAssertTrue(raw.related.contains("raw-luminance"))
    let range = try XCTUnwrap(topics.first { $0.id == "raw-luminance" })
    XCTAssertTrue(range.matches("luminance midtones"))
    XCTAssertTrue(range.matches("sample brightness feather"))
    XCTAssertTrue(raw.related.contains("raw-color-range"))
    let color = try XCTUnwrap(topics.first { $0.id == "raw-color-range" })
    XCTAssertTrue(color.matches("color range refine"))
    XCTAssertTrue(color.matches("sample option shift"))
    XCTAssertTrue(raw.related.contains("raw-brush"))
    let rawBrush = try XCTUnwrap(topics.first { $0.id == "raw-brush" })
    XCTAssertTrue(rawBrush.matches("raw brush option erase"))
    XCTAssertTrue(rawBrush.matches("flow density"))
    XCTAssertFalse(topics.contains { $0.matches("no matching phrase 77") })
    XCTAssertTrue(JSONSerialization.isValidJSONObject(PhotatoHelpContent.capabilities))
  }

  @MainActor
  func testReferenceUsesInstalledMenuAvailabilityAndShortcuts() throws {
    let application = NSApplication.shared
    let previousMenu = application.mainMenu
    defer { application.mainMenu = previousMenu }
    let app = PhotatoApp.makeDelegate(isolatedSession: true)
    app.buildMenus()
    let entries = PhotatoHelpContent.reference(in: application.mainMenu)
    let save = try XCTUnwrap(entries.first { $0.id == "menu:File > Save As…" })
    XCTAssertEqual(save.available, true)
    XCTAssertTrue(save.matches("cmd shift s"))
    let tutorials = try XCTUnwrap(entries.first { $0.id == "menu:Help > Hands-on Tutorials…" })
    XCTAssertEqual(tutorials.available, true)
    let brush = try XCTUnwrap(entries.first { $0.category == "Tool Reference" && $0.title == "Brush" })
    XCTAssertEqual(brush.shortcut, "B")
    XCTAssertEqual(brush.available, true)
    XCTAssertTrue(entries.contains { $0.category == "Menu Reference" && $0.available == false })
    XCTAssertEqual(Set(entries.map(\.id)).count, entries.count)
  }
}
