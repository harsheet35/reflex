import WebKit
import XCTest

@testable import Reflex

final class BoardTests: XCTestCase {
  @MainActor
  private func waitFor(_ check: () -> Bool) async throws {
    for _ in 0..<300 {
      if check() { return }
      try await Task.sleep(for: .milliseconds(20))
    }
    throw BoardTestError.timeout
  }
  private enum BoardTestError: Error { case timeout }

  @MainActor
  func testLocalRouting() async throws {
    let board = BoardController()
    try await waitFor { board.ready }
    board.provider = .ollama
    let cases: [(String, String?)] = [
      ("Move #42 to Review", "Review"), ("Actually, Done", "Done"),
      ("Move #42 to Review or Done", nil), ("Move it to Review", nil),
    ]
    for (command, expected) in Array(repeating: cases, count: 10).joined() {
      board.preview(command)
      try await waitFor { !board.resolving }
      XCTAssertEqual(board.session.pending?.destination.rawValue, expected)
      XCTAssertEqual(board.route, "Local rules · 0 calls")
      if expected != nil { print("Local route: \(board.timing)") }
    }
    XCTAssertTrue(board.attempts.isEmpty)
  }

  @MainActor
  func testModelStop() async throws {
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["REFLEX_PROVIDERS"]?.contains("Ollama") == true)
    let board = BoardController()
    try await waitFor { board.ready }
    board.provider = .ollama
    board.preview("Send ticket 42 for checking")
    try await Task.sleep(for: .milliseconds(60))
    board.stop()
    try await waitFor { !board.attempts.isEmpty }
    XCTAssertTrue(board.attempts[0].contains("Canceled"))
    XCTAssertNil(board.session.pending)
    board.preview("Mark ticket 42 as finished")
    try await waitFor { !board.resolving }
    let proposal = try XCTUnwrap(board.session.pending)
    XCTAssertEqual(proposal.destination.rawValue, "Done")
    board.confirm(proposal)
    try await waitFor { board.session.inFlight == nil }
    XCTAssertTrue(board.status.contains("Verified"))
  }

  @MainActor
  func testSteeringInWebKit() async throws {
    let board = BoardController()
    try await waitFor { board.ready }
    board.preview("Move #42 to Review")
    board.preview("Actually, Done")
    try await waitFor { board.session.pending != nil }
    let latest = try XCTUnwrap(board.session.pending)
    XCTAssertEqual(latest.destination.rawValue, "Done")
    _ = try await board.web.evaluateJavaScript("window.board.reorder(); true")
    board.confirm(latest)
    try await waitFor { board.session.inFlight == nil }
    let count = try await board.web.evaluateJavaScript(
      "document.querySelector('output').textContent")
    XCTAssertEqual(count as? String, "1 write")
    board.previewUndo()
    let undo = try XCTUnwrap(board.session.pending)
    board.confirm(undo)
    try await waitFor { board.session.inFlight == nil }
    let lane = try await board.web.evaluateJavaScript("window.board.read(42).ticket.lane")
    XCTAssertEqual(lane as? String, "Inbox")
    board.preview("Move #42 to Done")
    try await waitFor { board.session.pending != nil }
    let stale = try XCTUnwrap(board.session.pending)
    _ = try await board.web.evaluateJavaScript("window.board.simulateEdit(); true")
    try await waitFor { board.session.pending == nil }
    XCTAssertTrue(board.status.hasPrefix("Blocked."))
    XCTAssertNil(board.target)
    board.confirm(stale)
    try await waitFor { board.session.inFlight == nil }
    XCTAssertNil(board.session.undo)
    let writes = try await board.web.evaluateJavaScript(
      "document.querySelector('output').textContent")
    XCTAssertEqual(writes as? String, "3 writes")
  }
}
