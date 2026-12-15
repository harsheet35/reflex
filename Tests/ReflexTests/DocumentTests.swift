import AppKit
import XCTest

@testable import Reflex

final class DocumentTests: XCTestCase {
  func testFormatsAndInPlaceEdit() throws {
    let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
      .appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    for ext in ["txt", "PDF", "png", "jpg", "jpeg", "command", "html", "app"] {
      let file = folder.appendingPathComponent("notes." + ext)
      try Data("before".utf8).write(to: file)
      let proposal = DocumentOpen(
        try FinderTarget(URL(fileURLWithPath: XCTUnwrap(FinderTarget.canonical(file)))))
      if ["command", "html", "app"].contains(ext) {
        XCTAssertNil(proposal)
        continue
      }
      let open = try XCTUnwrap(proposal)
      XCTAssertEqual(open.app, ext == "txt" ? "TextEdit" : "Preview")
      XCTAssertTrue(open.unchanged)
      try Data("edited in place".utf8).write(to: file)
      XCTAssertFalse(open.unchanged)
    }
  }

  @MainActor
  func testDocumentHandoff() async throws {
    guard let path = ProcessInfo.processInfo.environment["REFLEX_DOCUMENT_FIXTURE"] else {
      throw XCTSkip("Needs a folder with Field notes.txt and Field notes.pdf")
    }
    let folder = URL(fileURLWithPath: path)
    for ext in ["txt", "pdf"] {
      let url = folder.appendingPathComponent("Field notes." + ext)
      let target = try FinderTarget(url)
      NSWorkspace.shared.activateFileViewerSelecting([url])
      let deadline = ContinuousClock.now + .seconds(4)
      while !(await FinderSelection.verify(target)) {
        guard ContinuousClock.now < deadline else {
          XCTFail("Finder did not select the test document")
          return
        }
      }
      let finder = try XCTUnwrap(NSWorkspace.shared.frontmostApplication)
      let locator = ControlLocator(pid: finder.processIdentifier)
      let proposals = try await locator.selectedDocuments(multiple: false)
      let proposal = try XCTUnwrap(proposals.first)
      guard proposal.file == target else {
        XCTFail("Unexpected file")
        return
      }
      try await locator.validateSelection(proposals)
      if ext == "txt" {
        let result = await proposal.open()
        XCTAssertTrue(result.hasPrefix("Verified"), result)
      } else {
        let finder = FinderController(focus: { 1 })
        await finder.preview(in: folder, name: url.lastPathComponent).value
        finder.open(proposal)
        for _ in 0..<65 where finder.checking || finder.dispatched {
          try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(finder.status.hasPrefix("Verified"), finder.status)
      }
    }
  }
}
