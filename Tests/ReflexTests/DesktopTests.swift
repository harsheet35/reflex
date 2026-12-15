import AppKit
import XCTest

@testable import Reflex

final class DesktopTests: XCTestCase {
  func testGuideCorrections() throws {
    let names = ["Search", "Share", "Tags"]
    var plan = try XCTUnwrap(Guide(available: names, startingAt: "share"))
    XCTAssertFalse(plan.move("switch to Finder"))
    XCTAssertTrue(plan.move("Actually, show Search."))
    XCTAssertFalse(plan.move("back"))
    XCTAssertTrue(plan.move("Next."))
    XCTAssertEqual(plan.name, "Share")
    XCTAssertNil(Guide(available: names, startingAt: "search then send", sequence: true))
    XCTAssertNil(Guide(available: ["Share", "Share…"], startingAt: "share"))
  }

  func testExplicitCommands() {
    XCTAssertEqual(DesktopCommand(" Switch to Activity Monitor "), .switchTo("Activity Monitor"))
    XCTAssertEqual(DesktopCommand("Show controls"), .controls)
    XCTAssertEqual(DesktopCommand("Highlight controls"), .show("controls"))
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
    let snapshot = ControlLocator(pid: finder.processIdentifier)
    let names = try await snapshot.controls()
    XCTAssertTrue(names.contains("Search"))
    if ProcessInfo.processInfo.environment["REFLEX_TIMINGS"] == "1" {
      var lists: [Duration] = []
      var lookups: [Duration] = []
      for _ in 0..<30 {
        let start = ContinuousClock.now
        let controls = try await snapshot.controls()
        let listed = ContinuousClock.now
        XCTAssertTrue(controls.contains("Search"))
        _ = try await snapshot.locate("Search")
        lists.append(start.duration(to: listed))
        lookups.append(listed.duration(to: .now))
      }
      for (name, samples) in [("list", lists), ("resolve", lookups)] {
        let sorted = samples.sorted()
        print("Finder AX \(name) n=30 p50=\(sorted[14]) p95=\(sorted[28])")
      }
    }
    let desktop = DesktopController()
    desktop.toggle()
    defer { desktop.close() }
    desktop.preview("Show Search")
    desktop.reset()
    try await Task.sleep(for: .milliseconds(400))
    XCTAssertFalse(desktop.status.contains("Showing"))
    desktop.submit("Show controls", useModel: false)
    for _ in 0..<40 where desktop.status.hasPrefix("Looking") {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertTrue(desktop.controls.contains("Search"), desktop.status)
    desktop.preview("Highlight Search")
    for _ in 0..<40 where desktop.status.hasPrefix("Looking") {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertTrue(desktop.status.hasPrefix("Showing"), desktop.status)
    XCTAssertTrue(
      NSApp.windows.contains {
        $0.isVisible && $0.ignoresMouseEvents && $0.frame.width == frame.width + 10
      })
    XCTAssertTrue(
      NSApp.windows.contains {
        $0.title == "Reflex Guide" && $0.isVisible && $0.ignoresMouseEvents
      })
    XCTAssertEqual(workspace.frontmostApplication, finder)
    XCTAssertEqual(desktop.guide?.name, "Search")
    desktop.follow("next")
    desktop.follow("Stop.")
    try await Task.sleep(for: .milliseconds(350))
    XCTAssertNil(desktop.guide)
    XCTAssertFalse(desktop.showing)
    desktop.submit("Show Search then Share", useModel: false)
    for _ in 0..<40 where !desktop.showing { try await Task.sleep(for: .milliseconds(100)) }
    XCTAssertEqual(desktop.guide?.progress, "1 of 2", desktop.status)
    desktop.follow("next")
    for _ in 0..<40 where !desktop.showing { try await Task.sleep(for: .milliseconds(100)) }
    XCTAssertEqual(desktop.guide?.name, "Share", desktop.status)
    desktop.follow("back")
    desktop.follow("next")
    desktop.follow("Actually, Search")
    for _ in 0..<40 where !desktop.showing { try await Task.sleep(for: .milliseconds(100)) }
    XCTAssertEqual(desktop.guide?.name, "Search", desktop.status)
    XCTAssertTrue(desktop.showing)
    let other = folder.appendingPathComponent("other")
    try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
    let second = other.appendingPathComponent("second.txt")
    try Data().write(to: second)
    try await reveal(second)
    do {
      _ = try await snapshot.locate("Search")
      XCTFail("A new window must not inherit the first selection")
    } catch ControlError.changed {
    } catch ControlError.notFound {}

    for _ in 0..<15 where desktop.status.hasPrefix("Showing") {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertNil(desktop.guide)
    XCTAssertFalse(desktop.status.hasPrefix("Showing"))
    XCTAssertFalse(NSApp.windows.contains { $0.title == "Reflex Guide" && $0.isVisible })
    XCTAssertFalse(
      NSApp.windows.contains {
        $0.isVisible && $0.ignoresMouseEvents && $0.frame.width == frame.width + 10
      })
  }
}
