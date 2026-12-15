import AppKit
import XCTest

@testable import Reflex

final class NativeInputTests: XCTestCase {
  func testLiteralPayload() {
    let literal = "press #1 then open selected files"
    XCTAssertEqual(DesktopCommand("TYPE " + literal), .insert(literal))
    XCTAssertEqual(DesktopCommand("Insert café 🐈"), .insert("café 🐈"))
    XCTAssertNil(DesktopCommand("typewriter"))
    XCTAssertTrue(TextInsertion.valid(String(repeating: "a", count: 120)))
  }

  func testInvalidPayloadStaysLocal() {
    for text in ["", "hello\npress #1", "hello\tworld", String(repeating: "a", count: 121)] {
      XCTAssertEqual(CommandRoute("Type " + text), .desktop)
      XCTAssertFalse(TextInsertion.valid(text))
    }
  }

  @MainActor
  func testDisposableTextEditInsertion() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_NATIVE_TEST"] == "1")
    let file = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
      .appendingPathComponent("Reflex-\(UUID().uuidString).txt")
    try Data().write(to: file, options: .withoutOverwriting)
    let workspace = NSWorkspace.shared
    let app = try XCTUnwrap(workspace.urlForApplication(withBundleIdentifier: "com.apple.TextEdit"))
    let editor = try await workspace.open(
      [file], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    let first = TextInsertion(pid: editor.processIdentifier, text: "Café 🐈")
    let stale = TextInsertion(pid: editor.processIdentifier, text: "Stale")
    for _ in 0..<40 {
      try await Task.sleep(for: .milliseconds(100))
      if (try? await first.preview().resolvingSymlinksInPath()) == file { break }
    }
    let firstURL = try await first.preview()
    let secondURL = try await stale.preview()
    guard firstURL.resolvingSymlinksInPath() == file, secondURL == firstURL else {
      return XCTFail("TextEdit did not focus the disposable file")
    }
    let verified = try await first.insert()
    XCTAssertTrue(verified)
    for proposal in [first, stale] {
      do {
        _ = try await proposal.insert()
        XCTFail("Accepted a spent or stale approval")
      } catch ControlError.changed {}
    }
  }
}
