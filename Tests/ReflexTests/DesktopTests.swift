import AppKit
import XCTest

@testable import Reflex

final class DesktopTests: XCTestCase {
  func testExplicitCommands() {
    XCTAssertEqual(DesktopCommand(" Switch to Activity Monitor "), .switchTo("Activity Monitor"))
    XCTAssertEqual(DesktopCommand("SHOW Search"), .show("Search"))
    XCTAssertEqual(DesktopCommand("Highlight  Add Tags"), .show("Add Tags"))
    for text in ["switch to ", "don't switch to Finder", "click Search", "show", "confirm"] {
      XCTAssertNil(DesktopCommand(text))
    }
  }

  @MainActor
  func testFinderHighlightAndCancellation() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_DESKTOP_TEST"] == "1")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("sample.txt")
    try Data().write(to: file)
    let workspace = NSWorkspace.shared
    func reveal(_ url: URL) async throws {
      let files = try await FinderTarget.search(
        in: url.deletingLastPathComponent(), name: url.lastPathComponent)
      let file = try XCTUnwrap(files.first)
      workspace.activateFileViewerSelecting([url])
      let selected = await FinderSelection.verify(file)
      XCTAssertTrue(selected, "Finder did not focus the test file")
    }
    try await reveal(file)
    let finder = try XCTUnwrap(workspace.frontmostApplication)
    XCTAssertEqual(finder.bundleIdentifier, "com.apple.finder")
    let locator = ControlLocator(pid: finder.processIdentifier)
    // Finder can publish the selection before its toolbar is visible to hit testing.
    let deadline = ContinuousClock.now + .seconds(3)
    var bounds: CGRect?
    while bounds == nil && ContinuousClock.now < deadline && finder.isActive {
      do {
        bounds = try await locator.locate("Search")
      } catch ControlError.notFound {
        try await Task.sleep(for: .milliseconds(100))
      }
    }
    let frame = try XCTUnwrap(bounds, "Keep Finder active with the Search button visible")
    XCTAssertFalse(frame.isEmpty)
    do {
      _ = try await locator.locate(UUID().uuidString)
      XCTFail("Unexpected match")
    } catch ControlError.notFound {}
    let desktop = DesktopController()
    desktop.toggle()
    defer { desktop.close() }
    desktop.preview("Show Search")
    desktop.reset()
    try await Task.sleep(for: .milliseconds(400))
    XCTAssertFalse(desktop.status.contains("Showing"))
    desktop.preview("Show Search")
    for _ in 0..<40 where desktop.status.hasPrefix("Looking") {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertTrue(desktop.status.hasPrefix("Showing"), desktop.status)
    XCTAssertTrue(
      NSApp.windows.contains {
        $0.isVisible && $0.ignoresMouseEvents && $0.frame.width == frame.width + 10
      })
    XCTAssertEqual(workspace.frontmostApplication, finder)
    let other = folder.appendingPathComponent("other")
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    let second = other.appendingPathComponent("second.txt")
    try Data().write(to: second)
    try await reveal(second)
    for _ in 0..<15 where desktop.status.hasPrefix("Showing") {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertFalse(desktop.status.hasPrefix("Showing"))
    XCTAssertFalse(
      NSApp.windows.contains {
        $0.isVisible && $0.ignoresMouseEvents && $0.frame.width == frame.width + 10
      })
  }
}
