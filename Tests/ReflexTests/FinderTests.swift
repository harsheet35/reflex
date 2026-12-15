import AppKit
import XCTest

@testable import Reflex

final class FinderTests: XCTestCase {
  private func fixture() throws -> URL {
    let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
      .appendingPathComponent("reflex-" + UUID().uuidString)
    addTeardownBlock { try FileManager.default.removeItem(at: root) }
    for folder in ["April", "May"] {
      let directory = root.appendingPathComponent(folder)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try Data(folder.utf8).write(to: directory.appendingPathComponent("report.txt"))
    }
    return root
  }

  func testExactSearchAndReplacement() async throws {
    let root = try fixture()
    let files = try await FinderTarget.search(in: root, name: "report.txt")
    XCTAssertEqual(files.count, 2)
    let target = try XCTUnwrap(files.first)
    let link = root.appendingPathComponent("report.txt")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target.url)
    let withoutLinks = try await FinderTarget.search(in: root, name: "report.txt")
    XCTAssertEqual(files, withoutLinks)
    try Data("new".utf8).write(to: target.url, options: .atomic)
    XCTAssertNotEqual(try FinderTarget(target.url), target)
  }

  @MainActor
  func testStopAndPermission() async throws {
    let root = try fixture()
    let controller = FinderController(authorized: { false })
    let pending = controller.preview(in: root, name: "report.txt")
    controller.stop()
    await pending.value
    XCTAssertTrue(controller.matches.isEmpty)
    await controller.preview(in: root, name: "report.txt").value
    XCTAssertEqual(controller.matches.count, 2)
    XCTAssertFalse(controller.dispatched)
    controller.confirm(try XCTUnwrap(controller.matches.first))
    XCTAssertTrue(controller.status.contains("Accessibility"))
    XCTAssertTrue(controller.matches.isEmpty)
  }

  @MainActor
  func testWindowChangedDuringApproval() async throws {
    let root = try fixture()
    var window = 1
    let controller = FinderController(authorized: { true }, focus: { window })
    await controller.preview(in: root, name: "report.txt").value
    controller.confirm(try XCTUnwrap(controller.matches.first))
    window = 2
    for _ in 0..<100 where controller.checking { try await Task.sleep(for: .milliseconds(10)) }
    XCTAssertTrue(controller.status.contains("focus"))
    XCTAssertFalse(controller.dispatched)
  }

  @MainActor
  func testReplacementCancelsApproval() async throws {
    let root = try fixture()
    let controller = FinderController(authorized: { true }, focus: { 1 })
    await controller.preview(in: root, name: "report.txt").value
    let target = try XCTUnwrap(controller.matches.last)
    try Data("replacement".utf8).write(to: target.url, options: .atomic)
    controller.confirm(target)
    for _ in 0..<100 where controller.checking { try await Task.sleep(for: .milliseconds(10)) }
    XCTAssertTrue(controller.status.contains("changed"))
    XCTAssertTrue(controller.matches.isEmpty)
    XCTAssertFalse(controller.dispatched)
  }

  @MainActor
  func testLiveFinder() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_FINDER_TEST"] == "1")
    XCTAssertTrue(AXIsProcessTrusted())
    let root = try fixture()
    let files = try await FinderTarget.search(in: root, name: "report.txt")
    let may = try XCTUnwrap(files.last)
    XCTAssertEqual(may.url.deletingLastPathComponent().lastPathComponent, "May")
    // XCTest has no key window. Only the initiating window is simulated.
    let controller = FinderController(focus: { 1 })
    await controller.preview(in: root, name: "report.txt").value
    controller.confirm(may)
    for _ in 0..<55 {
      if !controller.checking && !controller.dispatched { break }
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertTrue(controller.status.hasPrefix("Verified selection"), controller.status)
    let wrong = await FinderSelection.verify(try XCTUnwrap(files.first))
    XCTAssertFalse(wrong)
  }
}
