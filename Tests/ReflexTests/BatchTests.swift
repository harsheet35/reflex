import AppKit
import XCTest

@testable import Reflex

final class BatchTests: XCTestCase {
  func testExplicitPlural() {
    XCTAssertEqual(DesktopCommand("Open selected files"), .openSelection(multiple: true))
    XCTAssertEqual(DesktopCommand("Open selected file"), .openSelection(multiple: false))
    XCTAssertNil(DesktopCommand("Open selected files then send"))
  }

  @MainActor
  func testBatch() async throws {
    guard let path = ProcessInfo.processInfo.environment["REFLEX_DOCUMENT_FIXTURE"] else {
      throw XCTSkip("Needs synthetic documents")
    }
    let folder = URL(fileURLWithPath: path)
    let urls = ["pdf", "txt"].map { folder.appendingPathComponent("Field notes." + $0) }
    let expected = try urls.map { try FinderTarget($0) }
    let workspace = NSWorkspace.shared
    workspace.activateFileViewerSelecting(urls)
    let finder = try XCTUnwrap(
      NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
    let locator = ControlLocator(pid: finder.processIdentifier)
    var files: [DocumentOpen] = []
    for _ in 0..<30 {
      try await Task.sleep(for: .milliseconds(100))
      if finder.isActive, let found = try? await locator.selectedDocuments(multiple: true),
        found.map(\.file) == expected
      {
        files = found
        break
      }
    }
    guard files.count == 2 else {
      XCTFail("Finder did not expose both files")
      return
    }
    do {
      _ = try await locator.selectedDocuments(multiple: false)
      XCTFail("Singular request must not open multiple files")
    } catch ControlError.notFound {}
    try await locator.validateSelection(files)
    let desktop = DesktopController()
    desktop.toggle()
    defer { desktop.close() }
    desktop.submit("Open selected files", useModel: false)
    for _ in 0..<30 where desktop.documents.isEmpty {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertEqual(desktop.documents.map(\.file), expected, desktop.status)
    desktop.confirmDocuments(desktop.documents)
    desktop.reset()
    try await Task.sleep(for: .milliseconds(250))
    XCTAssertTrue(finder.isActive)
    workspace.activateFileViewerSelecting([urls[0]])
    let ready = await FinderSelection.verify(expected[0])
    XCTAssertTrue(ready)
    do {
      try await locator.validateSelection(files)
      XCTFail("Selection drift accepted")
    } catch ControlError.changed {}
  }
}
