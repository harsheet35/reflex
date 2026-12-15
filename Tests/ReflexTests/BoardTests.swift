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
      XCTAssertEqual(board.session.pending?.first?.destination.rawValue, expected)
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
    XCTAssertEqual(proposal[0].destination.rawValue, "Done")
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
    XCTAssertEqual(latest[0].destination.rawValue, "Done")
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

  @MainActor
  func testClickSelectionCorrectionAndUndo() async throws {
    let board = BoardController()
    try await waitFor { board.ready }
    _ = try await board.web.evaluateJavaScript(
      """
      for (const id of [42,16]) document.querySelector('[data-id="' + id + '"]').click(); true
      """)
    try await waitFor { board.selected == [42, 16] }
    let selected = try await board.web.evaluateJavaScript(
      "Array.from(document.querySelectorAll('[aria-pressed=true]'), card => Number(card.dataset.id))")
    XCTAssertEqual(selected as? [Int], [42,16])
    board.choose(.review)
    try await waitFor { board.session.pending != nil }
    let first = try XCTUnwrap(board.session.pending)
    XCTAssertEqual(first.map(\.ticket.id), [42, 16])
    _ = try await board.web.evaluateJavaScript("window.board.reorder(); true")
    board.preview("Actually, Done")
    board.confirm(first)
    try await waitFor { board.session.pending != nil }
    let revised = try XCTUnwrap(board.session.pending)
    XCTAssertEqual(revised.map(\.destination.rawValue), ["Done", "Done"])
    board.confirm(revised)
    try await waitFor { board.session.inFlight == nil }
    XCTAssertTrue(board.status.hasPrefix("Verified"))
    let visible = try await board.web.evaluateJavaScript(
      "document.querySelector('#history').click(); document.querySelector('#log').getBoundingClientRect().height")
    XCTAssertGreaterThan(visible as? Double ?? 0, 0)
    board.previewUndo()
    board.confirm(try XCTUnwrap(board.session.pending))
    try await waitFor { board.session.inFlight == nil }
    let state = try await board.web.evaluateJavaScript(
      "[42,16].map(id => board.read(id).ticket.lane)")
    XCTAssertEqual(state as? [String], ["Inbox", "Inbox"])
  }

  @MainActor
  func testPartialReadbackAndLostAcknowledgment() async throws {
    for drift in [false, true] {
      let board = BoardController()
      try await waitFor { board.ready }
      board.preview("Move #42 and #16 to Done")
      try await waitFor { board.session.pending != nil }
      _ = try await board.web.evaluateJavaScript(
        """
        const original = window.board.commitAll;
        window.board.commitAll = moves => {
          original(moves);
          if (\(drift)) window.board.simulateEdit();
          throw Error('lost acknowledgment');
        }; true
        """)
      board.confirm(try XCTUnwrap(board.session.pending))
      board.stop()
      try await waitFor { board.session.inFlight == nil }
      if drift {
        XCTAssertTrue(board.status.contains("Verified #16. Could not verify #42"), board.status)
        XCTAssertNil(board.session.undo)
      } else {
        XCTAssertEqual(board.session.undo?.count, 2)
      }
    }
  }

  @MainActor
  func testSkipMissingAndDuplicates() async throws {
    let board = BoardController()
    try await waitFor { board.ready }
    for command in [
      "Move 42 and 42 to Review", "Move 42 and 999 to Done", "Move 42 and 71 to Review",
      "Move 42, 16, 71 and 29 to Done",
    ] {
      board.preview(command)
      try await waitFor { !board.resolving }
      XCTAssertNil(board.session.pending, command)
    }
    board.preview("Move tickets 42, 16 and 71 to Done")
    try await waitFor { board.session.pending != nil }
    board.preview("Skip 16")
    try await waitFor { board.session.pending != nil }
    XCTAssertEqual(board.session.pending?.map(\.ticket.id), [42, 71])
    board.stop()
    XCTAssertNil(board.session.pending)
  }
}
