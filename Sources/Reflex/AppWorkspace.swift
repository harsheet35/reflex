import AppKit

struct WorkspaceApp: Codable, Equatable, Identifiable {
  let id: String
  let url: URL
  let name: String
}

extension WorkspaceApp {
  init?(_ app: NSRunningApplication) {
    guard app.activationPolicy == .regular, !app.isTerminated, app != .current,
      let id = app.bundleIdentifier, let url = app.bundleURL, let name = app.localizedName,
      url.pathExtension == "app"
    else { return nil }
    self.init(id: id, url: url, name: name)
  }

  func resolve() throws -> NSRunningApplication? {
    guard url.isFileURL, url.pathExtension == "app", Bundle(url: url)?.bundleIdentifier == id,
      FileManager.default.fileExists(atPath: url.path)
    else { throw WorkspaceError.changed(name) }
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter {
      !$0.isTerminated
    }
    if running.isEmpty { return nil }
    guard running.count == 1, let app = running.first, WorkspaceApp(app) == self else {
      throw WorkspaceError.changed(name)
    }
    return app
  }
}

enum WorkspaceError: LocalizedError {
  case changed(String)
  case folderChanged
  case invalid
  var errorDescription: String? {
    switch self {
    case .changed(let name): "\(name) changed or is unavailable. Review the apps again."
    case .folderChanged: "Search folder changed. Choose the folder again and preview a new search."
    case .invalid: "Choose 2 to 5 different apps and a workspace name."
    }
  }
}

struct AppWorkspace: Codable, Equatable, Identifiable {
  var id = UUID()
  var name = ""
  var apps: [WorkspaceApp] = []
  var routine: RoutineSearch?

  struct Step: Identifiable {
    let app: WorkspaceApp
    let running: NSRunningApplication?
    var id: String { app.id }
    func check() throws {
      guard try app.resolve() == running, running?.isTerminated != true else {
        throw WorkspaceError.changed(app.name)
      }
    }
  }

  func review() throws -> [Step] {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      (2...5).contains(apps.count), Set(apps.map(\.id)).count == apps.count
    else { throw WorkspaceError.invalid }
    return try apps.map { Step(app: $0, running: try $0.resolve()) }
  }
}

@MainActor
final class WorkspaceController: ObservableObject {
  @Published private(set) var saved: [AppWorkspace]
  @Published private(set) var preview: [AppWorkspace.Step] = []
  @Published private(set) var status = ""
  @Published private(set) var busy = false
  @Published private(set) var files: [FinderTarget] = []
  @Published private(set) var selected: FinderTarget?
  private(set) var search: RoutineSearch?
  private var previewWorkspace: UUID?
  var choosingFolder = false
  private(set) var focusing = false
  private let defaults: UserDefaults
  private var task: Task<Void, Never>?
  private static let key = "appWorkspaces"

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    saved =
      defaults.data(forKey: Self.key).flatMap {
        try? JSONDecoder().decode([AppWorkspace].self, from: $0)
      } ?? []
  }

  private func store(_ updated: [AppWorkspace]) {
    do {
      defaults.set(try JSONEncoder().encode(updated), forKey: Self.key)
      saved = updated
    } catch { status = "Couldn’t save this workspace." }
  }

  func remove(_ workspace: AppWorkspace) {
    guard !busy else { return }
    cancel()
    store(saved.filter { $0.id != workspace.id })
  }

  func review(_ workspace: AppWorkspace, save: Bool = false) {
    guard !busy else { return }
    cancel()
    do {
      var item = workspace
      item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
      let steps = try item.review()
      if save {
        guard
          !saved.contains(where: {
            $0.id != item.id && $0.name.caseInsensitiveCompare(item.name) == .orderedSame
          })
        else {
          status = "That name is taken. Choose another."
          return
        }
        store([item] + saved.filter { $0.id != item.id })
        guard saved.first == item else { return }
      }
      preview = steps
    } catch { status = error.localizedDescription }
  }

  func review(_ routine: Routine, folder: URL?) {
    guard !busy else { return }
    guard let query = routine.file else {
      review(routine.workspace)
      return
    }
    cancel()
    guard let folder else {
      status = "Choose a search folder, then preview again."
      return
    }
    guard let request = RoutineSearch(folder: folder, query: query, day: routine.day) else {
      status = "Choose an existing, readable search folder."
      return
    }
    find(request, workspace: routine.workspace)
  }

  func saveRoutine() {
    guard !busy, !files.isEmpty, let search,
      let index = saved.firstIndex(where: { $0.id == previewWorkspace })
    else { return }
    var updated = saved
    updated[index].routine = search
    store(updated)
  }

  func replay(_ id: UUID) {
    guard !busy else { return }
    cancel()
    guard let item = saved.first(where: { $0.id == id }), let request = item.routine else {
      status = "Save a routine from a file preview first."
      return
    }
    find(request, workspace: item)
  }

  private func find(_ request: RoutineSearch, workspace: AppWorkspace) {
    status = "Finding matching files…"
    busy = true
    task = Task {
      defer {
        busy = false
        task = nil
      }
      do {
        let results = try await request.matches()
        try Task.checkCancellation()
        guard !results.isEmpty else {
          status = "No matching files. Check the name, folder or date."
          return
        }
        preview = try workspace.review()
        previewWorkspace = workspace.id
        search = request
        files = results
        selected = results.count == 1 ? results.first : nil
        status = ""
      } catch {
        if !Task.isCancelled { status = error.localizedDescription }
      }
    }
  }

  func choose(_ file: FinderTarget) {
    guard !busy, files.contains(file) else { return }
    selected = file
  }

  func cancel() {
    if busy {
      task?.cancel()
      status = "Stopped. Apps already requested may still open."
    } else {
      status = ""
    }
    preview = []
    previewWorkspace = nil
    search = nil
    files = []
    selected = nil
  }

  func start(pasteboard: NSPasteboard = .general) {
    guard !busy, let focus = preview.first else { return }
    let steps = preview
    let request = search
    let matches = files
    let file = selected
    guard request == nil || file != nil else { return }
    let clipboardVersion = file == nil ? nil : pasteboard.changeCount
    cancel()
    busy = true
    status = "Checking apps…"
    task = Task {
      defer {
        focusing = false
        busy = false
        task = nil
      }
      var opened: [String] = []
      var sent = false
      do {
        try Task.checkCancellation()
        if let request {
          guard try await request.matches() == matches else {
            status = "Files changed. Preview again before starting."
            return
          }
          try Task.checkCancellation()
        }
        for step in steps { try step.check() }
        var companions: [(WorkspaceApp, NSRunningApplication)] = []
        for step in steps.dropFirst() {
          try Task.checkCancellation()
          try focus.check()
          try step.check()
          if let running = step.running {
            companions.append((step.app, running))
            continue
          }
          status = "Opening \(step.app.name)…"
          sent = true
          let result = try await open(step.app, activate: false)
          try Task.checkCancellation()
          guard try step.app.resolve() == result else {
            throw WorkspaceError.changed(step.app.name)
          }
          opened.append(step.app.name)
          companions.append((step.app, result))
        }
        try Task.checkCancellation()
        for (app, running) in companions {
          guard try app.resolve() == running else { throw WorkspaceError.changed(app.name) }
        }
        try focus.check()
        status = "Focusing \(focus.app.name)…"
        sent = true
        focusing = true
        let front = try await open(focus.app, activate: true)
        try Task.checkCancellation()
        guard focus.running == nil || focus.running == front else {
          throw WorkspaceError.changed(focus.app.name)
        }
        for _ in 0..<25 {
          if NSWorkspace.shared.frontmostApplication == front { break }
          try await Task.sleep(for: .milliseconds(60))
        }
        if let request {
          guard try await request.matches() == matches else {
            status = "Apps started, but files changed. No path copied."
            return
          }
          try Task.checkCancellation()
        }
        guard NSWorkspace.shared.frontmostApplication == front, try focus.app.resolve() == front
        else {
          throw WorkspaceError.changed(focus.app.name)
        }
        for (app, running) in companions {
          guard try app.resolve() == running else { throw WorkspaceError.changed(app.name) }
        }
        if let file {
          guard pasteboard.changeCount == clipboardVersion else {
            status = "Apps started. You copied something else, so the clipboard was left alone."
            return
          }
          pasteboard.clearContents()
          status =
            pasteboard.setString(file.url.path, forType: .string)
            ? "Verified \(steps.count) apps. Copied the path to \(file.url.lastPathComponent)."
            : "Apps started. Couldn’t copy the path."
          return
        }
        status = "Last run verified \(steps.count) apps and brought \(focus.app.name) forward."
      } catch {
        guard !Task.isCancelled else { return }
        let partial = opened.isEmpty ? "" : "Opened \(opened.joined(separator:", ")). "
        status = partial + (sent ? "Run incomplete. " : "") + error.localizedDescription
      }
    }
  }

  private func open(_ app: WorkspaceApp, activate: Bool) async throws -> NSRunningApplication {
    let config = NSWorkspace.OpenConfiguration()
    config.activates = activate
    config.createsNewApplicationInstance = false
    config.promptsUserIfNeeded = false
    return try await NSWorkspace.shared.openApplication(at: app.url, configuration: config)
  }
}
