import AppKit
import FreefallClient
import XCTest
@testable import Reflex

final class LiveControlTests: XCTestCase {
  func testLabels() throws {
    XCTAssertEqual(ControlRequest("Open the third report result")?.labels, ["third report result", "report result 3"])
    XCTAssertEqual(ControlRequest("Click Save button")?.role, "AXButton")
    XCTAssertNil(ControlRequest("Open Finder"))
    XCTAssertNil(ControlRequest("Don't click Send"))
    XCTAssertNil(ControlRequest("Click the"))
  }

  @MainActor
  func testFixture() async throws {
    guard ProcessInfo.processInfo.environment["REFLEX_LIVE_CONTROL"] == "1" else {
      throw XCTSkip("Requires a local Freefall FixtureApp and Accessibility")
    }
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent(".build")
    let fixture = Process()
    fixture.executableURL = root.appendingPathComponent("bench/ReflexFixture.app/Contents/MacOS/FixtureApp")
    fixture.environment = ["PATH": "/usr/bin:/bin"]
    _ = NSApplication.shared
    fixture.standardError = FileHandle.nullDevice
    try fixture.run()
    defer { if fixture.isRunning { fixture.terminate() } }
    let pid = fixture.processIdentifier
    try await Task.sleep(for: .seconds(1))
    for _ in 0..<30 {
      if !AXNode.application(pid: pid).windows.isEmpty { break }
      try await Task.sleep(for: .milliseconds(100))
    }
    let app = AXNode.application(pid: pid)
    let locator = ControlLocator(pid: pid)
    let window = try XCTUnwrap(app.windows.first)
    func nodes(_ node: AXNode) -> [AXNode] { [node] + node.children.flatMap(nodes) }
    func find(_ id: String) throws -> AXNode {
      try XCTUnwrap(nodes(app.windows.first ?? window).first { $0.identifier == id }, id)
    }
    let field = try find("search-field")
    _ = AXUIElementSetAttributeValue(field.element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    try await Task.sleep(for: .milliseconds(80))
    XCTAssertEqual(AXUIElementSetAttributeValue(field.element, kAXValueAttribute as CFString,
                                               "invoice" as CFString), .success)
    try await Task.sleep(for: .milliseconds(100))
    let prompts = ["Click the Search button next to the invoice field", "Click the second invoice result",
                   "Select the first invoice result", "Open the third invoice result"]
    let ids = ["search-button", "result-2", "result-1", "result-3"]
    for i in prompts.indices {
      try await Task.sleep(for: .milliseconds(130))
      if let address = ProcessInfo.processInfo.environment["REFLEX_FIXTURE_PORT"], let port = UInt16(address) {
        let bundle = "io.github.harsheet35.ReflexFixture"
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        guard apps.count == 1, apps.first?.processIdentifier == pid else {
          XCTFail("Fixture identity changed")
          return
        }
        let url = URL(string: "ws://127.0.0.1:\(port)/v1/session")!
        let session = ClientSession(config: AgentSession.configuration(url: url, bundle: bundle, mode: .dryRun))
        defer { session.close() }
        let expected = try XCTUnwrap(find(ids[i]).frame)
        var ready = false
        var finished = false
        session.events.task = { task in
          if task.state == "done" || task.state == "stopped" { finished = true }
        }
        var received: UInt64?
        var line: String?
        session.events.frame = { _ in ready = true }
        session.events.commandDone = { cmd, outcome in
          guard line == nil else { return }
          received = DispatchTime.now().uptimeNanoseconds
          let press = cmd.line.hasPrefix("press #") && outcome.observed["id"] == ids[i]
          let click = cmd.line.hasPrefix("click ") && outcome.cursor.map { expected.contains($0) } == true
          line = cmd.line + " hit " + String(outcome.ok && (press || click))
        }
        session.events.error = { _ in
          guard line == nil else { return }
          received = DispatchTime.now().uptimeNanoseconds
          line = "error"
        }
        session.start()
        for _ in 0..<250 where !ready { try await Task.sleep(for: .milliseconds(20)) }
        guard ready else { XCTFail("No live frame"); return }
        try await Task.sleep(for: .milliseconds(250))
        let began = DispatchTime.now().uptimeNanoseconds
        session.sendText(prompts[i])
        for _ in 0..<800 where line == nil { try await Task.sleep(for: .milliseconds(20)) }
        print("FREEFALL", ids[i], line ?? "timeout", "ms", Double((received ?? DispatchTime.now().uptimeNanoseconds) - began)/1e6,
              "AX reads", session.elementReads.count)
        // Let Freefall publish its final task receipt before disconnecting.
        for _ in 0..<25 where !finished { try await Task.sleep(for: .milliseconds(20)) }
      }
      let start = DispatchTime.now().uptimeNanoseconds
      let request = try XCTUnwrap(ControlRequest(prompts[i]))
      let (_, rect) = try await locator.previewControl(request)
      let preview = DispatchTime.now().uptimeNanoseconds
      XCTAssertEqual(rect, try find(ids[i]).frame)
      try await locator.pressControl(request)
      let expected = i == 0 ? "Results for invoice" : "Opened invoice result " + String(ids[i].suffix(1))
      var verified = false
      for _ in 0..<30 {
        let label = i == 0 ? "result-label" : "opened-label"
        guard let result = nodes(window).first(where: { $0.identifier == label }) else {
          try await Task.sleep(for: .milliseconds(10))
          continue
        }
        if [result.value, result.label, result.title].contains(expected) { verified = true; break }
        try await Task.sleep(for: .milliseconds(10))
      }
      XCTAssertTrue(verified)
      print("REFLEX", ids[i], "preview ms", Double(preview - start)/1e6,
            "readback ms", Double(DispatchTime.now().uptimeNanoseconds - start)/1e6, verified)
    }
    let scanStart = DispatchTime.now().uptimeNanoseconds
    let box = try await ScreenLabel.scan("invoice result 2", pid: pid)
    print("LIVE OCR including capture ms", Double(DispatchTime.now().uptimeNanoseconds - scanStart)/1e6)
    let liveBox = try XCTUnwrap(box)
    XCTAssertTrue(try XCTUnwrap(find("result-2").frame).contains(CGPoint(x: liveBox.midX, y: liveBox.midY)))

    let sequence = try XCTUnwrap(ControlSequence("Steps: click invoice result 1; click invoice result 2; click invoice result 3"))
    let prepared = try await sequence.prepare(pid: pid)
    for (index, step) in prepared.enumerated() {
      try await step.locator.pressControl(step.request)
      try await Task.sleep(for: .milliseconds(90))
      XCTAssertEqual(try find("opened-label").value, "Opened invoice result " + String(index + 1))
    }

    let prior = try XCTUnwrap(ControlRequest(prompts[3]))
    do {
      try await locator.pressControl(prior)
      XCTFail("A second press reused an approval")
    } catch ControlError.changed {}
    let search = try XCTUnwrap(ControlRequest(prompts[0]))
    _ = try await locator.previewControl(search)
    XCTAssertEqual(AXUIElementSetAttributeValue(field.element, kAXValueAttribute as CFString,
                                               "receipt" as CFString), .success)
    do {
      try await locator.pressControl(search)
      XCTFail("Search ran after its context changed")
    } catch ControlError.notFound {}
    XCTAssertEqual(try find("opened-label").value, "Opened invoice result 3")
  }
}
