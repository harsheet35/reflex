import XCTest

@testable import Reflex

final class CommandTests: XCTestCase {
  func testRoutes() {
    XCTAssertEqual(CommandRoute("Switch to Finder"), .desktop)
    XCTAssertEqual(CommandRoute("Show Search"), .desktop)
    XCTAssertEqual(CommandRoute("Find report in May"), .files)
    XCTAssertEqual(CommandRoute("Replay Coding"), .workspaces)
    XCTAssertEqual(CommandRoute("Start Coding and find report"), .workspaces)
    XCTAssertEqual(CommandRoute("Move #42 to Review"), .sandbox)
    XCTAssertNil(CommandRoute("don't move #42"))
    XCTAssertNil(CommandRoute("delete report"))
  }
  func testModelOutputCannotInventTargetsOrActions() throws {
    let text = "Bring Finder forward"
    XCTAssertEqual(
      try CommandRouter.proposal(#"{"action":"switch","target":"Finder"}"#, for: text),
      "Switch to Finder")
    XCTAssertNil(try CommandRouter.proposal(#"{"action":"switch","target":"Terminal"}"#, for: text))
    XCTAssertNil(try CommandRouter.proposal(#"{"action":"confirm","target":"Finder"}"#, for: text))
    XCTAssertThrowsError(try CommandRouter.proposal("Finder", for: text))
  }
  @MainActor func testCancel() async throws {
    let desktop = DesktopController()
    desktop.submit("Bring Finder forward", useModel: true)
    XCTAssertTrue(desktop.thinking)
    desktop.reset()
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertFalse(desktop.thinking)
    XCTAssertNil(desktop.suggestion)
    XCTAssertNil(desktop.target)
  }
  func testLocalSuggestions() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_COMMAND_TEST"] == "1")
    for (text, expected) in [
      ("Bring Finder to the front", "Switch to Finder"),
      ("Locate the file report.pdf", "Find report.pdf"),
      ("Where is the Search button?", "Highlight Search"),
      ("Run my saved routine Coding", "Replay Coding"),
    ] {
      let proposal = try await CommandRouter.suggest(text)
      XCTAssertEqual(proposal, expected, text)
    }
  }
}
