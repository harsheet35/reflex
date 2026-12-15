import WebKit
import XCTest

@testable import Reflex

@MainActor
final class ReplayTests: XCTestCase {
  private func wait(_ condition: () -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(6)
    while !condition() {
      if ContinuousClock.now > end { throw CocoaError(.userCancelled) }
      try await Task.sleep(for: .milliseconds(1))
    }
  }

  func testDelayedReplay() async throws {
    enum Phase: CaseIterable { case response, approval, dispatched, committed }
    for phase in Phase.allCases {
      for changed in [false, true] {
        let board = BoardController()
        try await wait { board.ready }
        let change = changed ? "window.board.simulateEdit();" : ""
        if phase == .response {
          _ = try await board.web.evaluateJavaScript(
            """
            const original = window.board.read;
            window.board.read = async id => {
              const snapshot = original(id);
              await new Promise(resolve => setTimeout(resolve, 50));
              return snapshot;
            }; true
            """)
        }
        if phase == .dispatched || phase == .committed {
          // Delay the bridge, keeping the atomic JavaScript write synchronous.
          _ = try await board.web.evaluateJavaScript(
            """
            const original = window.board.commitAll;
            window.board.commitAll = async moves => {
              \(phase == .committed ? "const applied = original(moves);" : "")
              await new Promise(resolve => setTimeout(resolve, 50));
              \(change)
              return \(phase == .committed ? "applied" : "original(moves)");
            }; true
            """)
        }
        board.preview("Move 42 and 16 to Review")
        if phase == .response {
          try await Task.sleep(for: .milliseconds(5))
          if changed { board.stop() }
          try await Task.sleep(for: .milliseconds(80))
        }
        try await wait { !board.resolving }
        if changed && phase == .response {
          XCTAssertNil(board.session.pending)
        } else {
          let pending = try XCTUnwrap(board.session.pending)
          if phase == .approval {
            if changed { board.preview("Actually, Done") }
            try await Task.sleep(for: .milliseconds(50))
          }
          board.confirm(pending)
          if changed && phase == .approval {
            try await wait { !board.resolving }
            board.confirm(try XCTUnwrap(board.session.pending))
          }
          if phase == .dispatched || phase == .committed { board.stop() }
          try await wait { board.session.inFlight == nil }
        }
        if phase == .response {
          _ = try await board.web.evaluateJavaScript("window.board.read = original; true")
        }
        let versions = try await board.web.evaluateJavaScript(
          "[42,16].map(id=>board.read(id).ticket.version)")
        let lanes = try await board.web.evaluateJavaScript(
          "[42,16].map(id=>board.read(id).ticket.lane)")
        let expected: ([Int], [String])
        switch (phase, changed) {
        case (.response, true): expected = ([1, 1], ["Inbox", "Inbox"])
        case (.approval, true): expected = ([2, 2], ["Done", "Done"])
        case (.dispatched, true): expected = ([2, 1], ["Review", "Inbox"])
        case (.committed, true): expected = ([3, 2], ["Inbox", "Review"])
        default: expected = ([2, 2], ["Review", "Review"])
        }
        XCTAssertEqual(versions as? [Int], expected.0, "\(phase) \(changed)")
        XCTAssertEqual(lanes as? [String], expected.1, "\(phase) \(changed)")
      }
    }
  }

  func testWarmTimings() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_TIMINGS"] == "1")
    let board = BoardController()
    try await wait { board.ready }
    var previews = [Double]()
    var stops = [Double]()
    var commits = [Double]()
    func ms(_ start: UInt64) -> Double {
      Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }
    for index in 0...30 {
      let command = index.isMultiple(of: 2) ? "Move 42 and 16 to Done" : "Move 42 and 16 to Inbox"
      board.preview(command)
      let cancel = DispatchTime.now().uptimeNanoseconds
      board.stop()
      let stopTime = ms(cancel)
      XCTAssertNil(board.session.pending)
      let input = DispatchTime.now().uptimeNanoseconds
      board.preview(command)
      try await wait { board.session.pending != nil }
      let previewTime = ms(input)
      let moves = try XCTUnwrap(board.session.pending)
      let dispatch = DispatchTime.now().uptimeNanoseconds
      board.confirm(moves)
      try await wait { board.session.inFlight == nil }
      let commitTime = ms(dispatch)
      XCTAssertEqual(board.session.undo?.count, 2)
      if index > 0 {
        previews.append(previewTime)
        stops.append(stopTime)
        commits.append(commitTime)
      }
    }
    for (name, samples) in [("preview", previews), ("stop", stops), ("verified", commits)] {
      let sorted = samples.sorted()
      print("M3 \(name) n=30 p50=\(sorted[14]) p95=\(sorted[28]) ms")
    }
  }
}
