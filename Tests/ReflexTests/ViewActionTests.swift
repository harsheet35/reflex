import AppKit
import XCTest

@testable import Reflex

final class ViewActionTests: XCTestCase {
  func testExactViewIntents() {
    XCTAssertEqual(FinderViewMode(command: "Use list view."), .list)
    XCTAssertEqual(FinderViewMode(command: "Actually, Gallery view"), .gallery)
    XCTAssertEqual(FinderViewMode(command: "Switch to column view"), .column)
    for input in [
      "Delete", "Share", "Switch to Finder", "don't use list view", "list view then share",
    ] {
      XCTAssertNil(FinderViewMode(command: input))
    }
  }

  @MainActor
  func testVerifiedFinderChange() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_VIEW_TEST"] == "1")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
      "View-" + UUID().uuidString.prefix(8))
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    NSWorkspace.shared.open(folder)
    let finder = try XCTUnwrap(
      NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
    let locator = ControlLocator(pid: finder.processIdentifier)
    var preview: ViewChange?
    let deadline = ContinuousClock.now + .seconds(4)
    while ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(100))
      guard finder.isActive else { continue }
      do {
        preview = try await locator.prepareView(.list)
        if preview == nil { preview = try await locator.prepareView(.icon) }
        if preview?.title == folder.lastPathComponent { break }
      } catch ControlError.noWindow {
      } catch ControlError.notFound {
      } catch ControlError.changed {}
    }
    let first = try XCTUnwrap(preview)
    guard first.title == folder.lastPathComponent else {
      XCTFail("Unexpected Finder window")
      return
    }
    let desktop = DesktopController()
    desktop.toggle()
    defer { desktop.close() }
    desktop.submit("Use " + first.to.label, useModel: false)
    for _ in 0..<40 where desktop.pendingView == nil {
      try await Task.sleep(for: .milliseconds(50))
    }
    let proposed = try XCTUnwrap(desktop.pendingView, desktop.status)
    guard proposed.title == first.title else {
      XCTFail("Unexpected window")
      return
    }
    desktop.confirmView(proposed)
    desktop.reset()
    try await Task.sleep(for: .milliseconds(300))
    XCTAssertNil(desktop.viewReceipt)
    try await locator.checkView(first)
    desktop.submit("Use " + first.to.label, useModel: false)
    for _ in 0..<40 where desktop.pendingView == nil {
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertNotNil(desktop.pendingView)
    let replacement = try await locator.prepareView(first.to)
    let change = try XCTUnwrap(replacement)
    guard change.title == first.title else {
      XCTFail("Unexpected Finder window")
      return
    }
    do {
      _ = try await locator.applyView(first)
      XCTFail("Accepted stale approval")
    } catch ControlError.changed {}
    let applied = try await locator.applyView(change)
    XCTAssertTrue(applied)
    for _ in 0..<25 where desktop.pendingView != nil {
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertNil(desktop.pendingView)
    XCTAssertTrue(desktop.status.contains("Finder changed"), desktop.status)
    do {
      _ = try await locator.applyView(change)
      XCTFail("Replayed an approval")
    } catch ControlError.changed {}
    let inverse = try await locator.prepareView(change.from, restoring: change)
    let restored = try await locator.applyView(XCTUnwrap(inverse))
    XCTAssertTrue(restored)
    let noOp = try await locator.prepareView(change.from)
    XCTAssertNil(noOp)
    do {
      _ = try await locator.prepareView(change.from, restoring: change)
      XCTFail("Accepted stale restore")
    } catch ControlError.changed {}
  }
}
