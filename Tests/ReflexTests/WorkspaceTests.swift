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
}
