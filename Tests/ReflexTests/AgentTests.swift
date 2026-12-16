import FreefallClient
import FreefallCore
import XCTest

@testable import Reflex

final class AgentTests: XCTestCase {
  func testRepeatedReceiptsCannotAdvanceReplay() {
    var receipts = TaskReceipts()
    var task = TaskUpdated(taskID: "1", state: "done", title: "zoom in", origin: "model")
    XCTAssertFalse(receipts.accept(task))
    task.origin = "user"
    XCTAssertTrue(receipts.accept(task))
    XCTAssertFalse(receipts.accept(task))
    task.task_id = "2"
    XCTAssertTrue(receipts.accept(task))
  }

  func testNavigationGrammar() {
    XCTAssertEqual(NavigationSteps.parse("Steps: Next tab; Zoom in"), ["next tab", "zoom in"])
    XCTAssertEqual(NavigationSteps.parse("Type a; b"), ["Type a; b"])
    for text in ["Steps:", "Steps: next tab;", "Steps: next tab; press Return",
      "Steps: " + Array(repeating: "zoom in", count: 7).joined(separator: ";")]
    {
      XCTAssertNil(NavigationSteps.parse(text))
    }
  }

  @MainActor
  func testCaptureBoundary() throws {
    let url = try XCTUnwrap(URL(string: "ws://127.0.0.1:1234/test"))
    for mode in [InputMode.dryRun, .guide, .background] {
      let config = AgentSession.configuration(url: url, bundle: "example.fixture", mode: mode)
      XCTAssertEqual(config.targetApp, "example.fixture")
      XCTAssertTrue(config.isPrivate)
      XCTAssertTrue(config.confirmations)
      XCTAssertFalse(config.capture.includeOwnWindows)
      XCTAssertFalse(config.driveConsent)
      XCTAssertEqual(config.inputTap, mode == .background)
      XCTAssertTrue(config.interruptsOnInput)
    }
  }

  func testExecutorWithNoSystemEvents() throws {
    let poster = RecordingPoster()
    let sim = FreefallClient.Executor(mode: .dryRun, poster: poster)
    let guide = FreefallClient.Executor(mode: .guide, poster: poster)
    let display = DisplayGeometry(id: 1, x: 0, y: 0, widthPt: 640, heightPt: 480, scale: 1)
    let mapping = Mapping(shotW: 640, shotH: 480, display: display)
    for line in ["click 80 40", "scroll 320 240 0 90", "press control+tab", "type \"fixture\""] {
      let command = try XCTUnwrap(CommandParser.parse(line)?.command)
      poster.clear()
      XCTAssertTrue(sim.execute(command, mapping: mapping).ok)
      XCTAssertFalse(poster.log.isEmpty)
      poster.clear()
      XCTAssertFalse(guide.execute(command, mapping: mapping).ok)
      XCTAssertTrue(poster.log.isEmpty)
    }
  }
}
