import AppKit
import XCTest

@testable import Reflex

@MainActor
final class WorkspaceTests: XCTestCase {
  private func controller() throws -> (WorkspaceController, UserDefaults) {
    let suite = "reflex-tests-\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
    return (WorkspaceController(defaults: defaults), defaults)
  }

  func testInvalidWorkspaces() throws {
    var item = AppWorkspace(name: "Morning")
    let app = try fixture().apps[0]
    for count in [0, 1, 2, 6] {
      item.apps = Array(repeating: app, count: count)
      XCTAssertThrowsError(try item.review())
    }
  }

  private func fixture() throws -> AppWorkspace {
    let apps = try ["Finder", "Calculator"].map { name in
      let path =
        name == "Finder"
        ? "/System/Library/CoreServices/Finder.app" : "/System/Applications/Calculator.app"
      let url = URL(fileURLWithPath: path)
      let id = try XCTUnwrap(Bundle(url: url)?.bundleIdentifier)
      let localized = NSRunningApplication.runningApplications(withBundleIdentifier: id).first?
        .localizedName
      return WorkspaceApp(id: id, url: url, name: localized ?? name)
    }
    return AppWorkspace(name: "Morning", apps: apps)
  }

  func testSaveEditConflictAndRemoval() throws {
    let (controller, defaults) = try controller()
    var item = try fixture()
    controller.review(item, save: true)
    XCTAssertEqual(controller.preview.count, 2, controller.status)
    XCTAssertEqual(WorkspaceController(defaults: defaults).saved, [item])
    var conflict = item
    conflict.id = UUID()
    conflict.name = "  morning "
    controller.review(conflict, save: true)
    XCTAssertTrue(controller.preview.isEmpty)
    XCTAssertEqual(controller.saved, [item])
    item.apps.reverse()
    controller.review(item, save: true)
    XCTAssertEqual(controller.preview.first?.id, item.apps.first?.id)
    XCTAssertEqual(WorkspaceController(defaults: defaults).saved, [item])
    controller.remove(item)
    XCTAssertTrue(WorkspaceController(defaults: defaults).saved.isEmpty)
  }

  func testCancelDiscardsApproval() async throws {
    let (controller, _) = try controller()
    controller.review(try fixture())
    controller.cancel()
    controller.start()
    XCTAssertFalse(controller.busy)
    controller.review(try fixture())
    controller.start()
    XCTAssertTrue(controller.busy)
    controller.cancel()
    for _ in 0..<20 where controller.busy { await Task.yield() }
    XCTAssertFalse(controller.busy)
    XCTAssertTrue(controller.status.hasPrefix("Stopped"))
    XCTAssertTrue(controller.preview.isEmpty)
  }

  func testChangedIdentityBlocksWholePreview() throws {
    var item = try fixture()
    let first = item.apps[0]
    item.apps[0] = WorkspaceApp(id: "invalid", url: first.url, name: first.name)
    let (controller, _) = try controller()
    controller.review(item, save: true)
    XCTAssertTrue(controller.preview.isEmpty)
    XCTAssertTrue(controller.saved.isEmpty)
    XCTAssertTrue(controller.status.contains(first.name))
  }

  func testRoutineCommandsAndAmbiguity() throws {
    let item = try fixture()
    let routine = try XCTUnwrap(
      Routine("Start my morning workspace and find yesterday’s report.", saved: [item]))
    XCTAssertEqual(routine.file?.name, "report")
    XCTAssertNotNil(routine.day)
    XCTAssertEqual(
      Routine("Launch Morning then find report dot txt in May", saved: [item])?.file?.parent, "May")
    XCTAssertNil(Routine("Start Morning and find ../secret", saved: [item]))
    XCTAssertNil(Routine("don't start Morning", saved: [item]))
    XCTAssertNil(Routine("Start Mor", saved: [item]))
    var other = item
    other.name = "My Morning"
    XCTAssertNil(Routine("Start my morning", saved: [item, other]))
  }

  private func waitForRun(_ controller: WorkspaceController) async throws {
    for _ in 0..<500 where controller.busy { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertFalse(controller.busy, controller.status)
  }

  private func reports() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try FileManager.default.removeItem(at: root) }
    let day = try XCTUnwrap(Calendar.current.dateInterval(of: .day, for: Date()))
    for name in ["April", "May", "Today"] {
      let dir = root.appendingPathComponent(name)
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let file = dir.appendingPathComponent("report.txt")
      try Data(name.utf8).write(to: file)
      let date = name == "Today" ? day.start : day.start.addingTimeInterval(-3600)
      try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
    }
    return root
  }

  func testRoutineChoiceStopAndDrift() async throws {
    let (controller, _) = try controller()
    let routine = try XCTUnwrap(
      Routine("Start Morning and find yesterday's report", saved: [try fixture()]))
    let root = try reports()
    controller.review(routine, folder: nil)
    XCTAssertTrue(controller.preview.isEmpty)
    controller.review(routine, folder: root)
    controller.cancel()
    try await waitForRun(controller)
    XCTAssertTrue(controller.preview.isEmpty)
    controller.review(routine, folder: root)
    try await waitForRun(controller)
    XCTAssertEqual(
      controller.files.map { $0.url.deletingLastPathComponent().lastPathComponent },
      ["April", "May"], controller.status)
    XCTAssertNil(controller.selected)
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.setString("untouched", forType: .string)
    controller.start(pasteboard: board)
    XCTAssertFalse(controller.busy)
    let choice = try XCTUnwrap(controller.files.last)
    controller.choose(choice)
    try FileManager.default.removeItem(at: choice.url)
    controller.start(pasteboard: board)
    try await waitForRun(controller)
    XCTAssertTrue(controller.status.hasPrefix("Files changed"), controller.status)
    XCTAssertEqual(board.string(forType: .string), "untouched")
  }

  func testLiveRoutine() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["REFLEX_ROUTINE_TEST"] == "1")
    let (controller, _) = try controller()
    let root = try reports()
    let item = try fixture()
    let routine = try XCTUnwrap(
      Routine("Start my Morning workspace and find yesterday’s report in May", saved: [item]))
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    controller.review(routine, folder: root)
    try await waitForRun(controller)
    let selected = try XCTUnwrap(controller.selected)
    XCTAssertEqual(selected.url.deletingLastPathComponent().lastPathComponent, "May")
    controller.start(pasteboard: board)
    try await waitForRun(controller)
    XCTAssertEqual(board.string(forType: .string), selected.url.path, controller.status)
    XCTAssertEqual(controller.status.contains("Copied"), true)
  }
}
