import XCTest

@testable import ReflexCore

final class SessionTests: XCTestCase {
  private func move(_ destination: Lane = .review) -> Move {
    Move(
      board: "session", ticket: Ticket(id: 42, title: "Sync", lane: .inbox, version: 1),
      destination: destination)
  }

  func testStrictParsing() {
    XCTAssertTrue(Intent.parse("Move #42 to Review", previous: nil)?.id == 42)
    XCTAssertTrue(Intent.parse("Actually, Done", previous: 42)?.destination == .done)
    XCTAssertTrue(Intent.parse("Actually, Done", previous: nil) == nil)
    XCTAssertTrue(Intent.parse("Move it to Done", previous: 42) == nil)
    XCTAssertTrue(Intent.parse("Move #42 to Review or Done", previous: nil) == nil)
  }

  func testCorrectionAndStop() {
    var s = Session()
    let first = s.revision
    let old = move()
    XCTAssertTrue(s.propose([old], for: first))
    s.invalidate()
    XCTAssertTrue(!s.propose([old], for: first))
    let newer = move(.done)
    XCTAssertTrue(s.propose([newer], for: s.revision))
    XCTAssertTrue(!s.dispatch([old]))
    XCTAssertTrue(s.pending == [newer])
    s.invalidate()
    XCTAssertTrue(!s.dispatch([newer]))
  }

  func testCommitOnceAndUndo() {
    var s = Session()
    let m = move()
    XCTAssertTrue(s.propose([m], for: s.revision))
    XCTAssertTrue(s.dispatch([m]))
    XCTAssertTrue(!s.dispatch([m]))
    s.invalidate()
    XCTAssertTrue(!s.propose([move()], for: s.revision))
    XCTAssertEqual(s.finish([m], observed: [m.expected]), .verified)
    XCTAssertTrue(s.undo?.first?.ticket.version == 2)
    XCTAssertTrue(s.undo?.first?.destination == .inbox)
  }

  func testFailedReadback() {
    var s = Session()
    let m = move()
    XCTAssertTrue(s.propose([m], for: s.revision))
    XCTAssertTrue(s.dispatch([m]))
    XCTAssertEqual(s.finish([m], observed: [m.ticket]), .unknown)
    XCTAssertTrue(s.undo == nil)
  }
}
