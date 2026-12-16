import AppKit
import FreefallClient
import FreefallCore
import SwiftUI

struct NavigationSteps {
  static let actions = ["next tab", "previous tab", "zoom in", "zoom out", "scroll down", "scroll up"]

  static func parse(_ request: String) -> [String]? {
    guard request.lowercased().hasPrefix("steps:") else { return [request] }
    let steps = request.dropFirst(6).split(separator: ";", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    guard (1...6).contains(steps.count), steps.allSatisfy(actions.contains) else { return nil }
    return steps
  }
}

// Freefall republishes every task after each transition.
struct TaskReceipts {
  private var finished = Set<String>()

  mutating func accept(_ task: TaskUpdated) -> Bool {
    guard task.origin == "user", !finished.contains(task.task_id) else { return false }
    if task.state == "done" || task.state == "stopped" { finished.insert(task.task_id) }
    return true
  }
}

@MainActor
final class AgentSession: ObservableObject {
  let app: NSRunningApplication
  let bundle: String
  @Published private(set) var active = false
  private var ready = false
  @Published private(set) var status = "Choose how Reflex can help."
  @Published private(set) var activity: [String] = []
  @Published private(set) var elapsed: Int?
  private var started: ContinuousClock.Instant?
  private var process: Process?
  private var client: ClientSession?
  private var overlay: OverlayController?
  private var timeout: Task<Void, Never>?
  private var escape: Any?
  private var activation: NSObjectProtocol?
  private var remaining: [String] = []
  private var window: AXUIElement?
  private var frameAfter: Double?
  private var answer = ""
  private var tasks = TaskReceipts()

  private func focusedWindow() -> AXUIElement? {
    let node = AXNode.application(pid: app.processIdentifier)
    guard let value = node.attr(kAXFocusedWindowAttribute),
      CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
  }

  init(app: NSRunningApplication, bundle: String) {
    self.app = app
    self.bundle = bundle
  }

  static func configuration(url: URL, bundle: String, mode: InputMode) -> SessionConfig {
    var config = SessionConfig()
    config.brainURL = url
    config.targetApp = bundle
    config.captureMode = .app
    config.capture.includeOwnWindows = false
    config.mode = mode
    config.confirmations = true
    config.interruptOnUserInput = true
    config.inputTap = mode == .background
    return config
  }

  @Published private(set) var meter = ""

  private func watchTarget() {
    activation = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] notice in
      let pid = (notice.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
      MainActor.assumeIsolated {
        guard let self, self.active, pid != self.app.processIdentifier else { return }
        self.stop("App changed. Remaining actions canceled.")
      }
    }
    escape = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
      if event.keyCode == 53 { self?.stop() }
    }
  }

  var showControl: ((CGRect, String) -> Void)?
  var hideControl: (() -> Void)?
  @Published private(set) var local = false
  @Published private(set) var confirmation: String?
  private var lookup: Task<Void, Never>?
  private var pendingControl: [ControlSequence.Press]?

  func scan(_ label: String) {
    guard !active, app.isActive, !app.isTerminated else { return }
    guard CGPreflightScreenCaptureAccess() else {
      status = "Allow Screen Recording in Setup, then reopen Reflex."
      return
    }
    active = true
    local = true
    watchTarget()
    activity = []
    elapsed = nil
    meter = "On-device text recognition · No model calls"
    status = "Reading visible text…"
    let pid = app.processIdentifier
    let start = ContinuousClock.now
    lookup = Task { [weak self] in
      do {
        let rect = try await ScreenLabel.scan(label, pid: pid)
        guard let self, !Task.isCancelled else { return }
        guard app.isActive else { stop("App changed."); return }
        let d = start.duration(to: .now).components
        elapsed = Int(d.seconds * 1000 + d.attoseconds / 1_000_000_000_000_000)
        guard let rect else { stop("No unique text match. Try the model for icons."); return }
        showControl?(rect, label)
        status = "Found “" + label + "”. This is a highlight only."
        try await Task.sleep(for: .seconds(4))
        stop("Found “" + label + "”.")
      } catch {
        if !Task.isCancelled { self?.stop("Keep one visible window open and allow Screen Recording.") }
      }
    }
  }

  func preview(_ request: ControlSequence, mode: InputMode) {
    guard !active, mode != .drive, app.isActive, !app.isTerminated else {
      status = "Reopen Reflex over the target app."
      return
    }
    let pid = app.processIdentifier
    active = true
    local = true
    watchTarget()
    activity = []
    elapsed = nil
    meter = "Accessibility · No model calls"
    status = "Finding control…"
    let start = ContinuousClock.now
    lookup = Task { [weak self] in
      do {
        let steps = try await request.prepare(pid: pid)
        let name = steps.map(\.name).joined(separator: "  ›  ")
        guard let first = steps.first else { throw ControlError.notFound }
        guard let self, !Task.isCancelled else { return }
        guard app.isActive else { stop("App changed."); return }
        let d = start.duration(to: .now).components
        elapsed = Int(d.seconds * 1000 + d.attoseconds / 1_000_000_000_000_000)
        if mode == .dryRun { stop("Would press “" + name + "”."); return }
        showControl?(first.frame, first.name)
        if mode == .background {
          pendingControl = steps
          confirmation = name
          status = "Review “" + name + "” before pressing."
        } else { status = "Showing “" + first.name + "”. Click it yourself." }
      } catch {
        if !Task.isCancelled { self?.stop(error.localizedDescription) }
      }
    }
    timeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(20))
      if !Task.isCancelled { self?.stop("Preview expired. Try again.") }
    }
  }

  func confirmControl() {
    guard let steps = pendingControl, app.isActive, !app.isTerminated else {
      stop("Target changed. Try again.")
      return
    }
    pendingControl = nil
    confirmation = nil
    status = "Rechecking target…"
    lookup = Task { [weak self] in
      do {
        guard let self else { return }
        for step in steps {
          try Task.checkCancellation()
          guard app.isActive, !app.isTerminated else { throw ControlError.changed }
          status = "Rechecking “" + step.name + "”…"
          try await step.locator.pressControl(step.request)
          try Task.checkCancellation()
          activity.append(step.name)
        }
        stop(steps.count == 1 ? "Press sent. Check the result in the app." : "Sequence sent. Check the result in the app.")
      } catch {
        if !Task.isCancelled { self?.stop(error.localizedDescription) }
      }
    }
  }

  func start(_ request: PlannerRequest, approved: PlannerRequest? = nil) {
    let mode = request.mode
    let instruction = request.instruction
    guard !active, !instruction.isEmpty, request.ready, mode != .drive,
      request.bundle == bundle, !request.hosted || approved == request else { return }
    guard !app.isTerminated, app.isActive,
      NSRunningApplication.runningApplications(withBundleIdentifier: bundle).count == 1
    else { status = "Reopen Reflex over the target app."; return }
    guard mode != .background || AXIsProcessTrusted() else {
      status = "Allow Accessibility for Reflex in System Settings."
      return
    }
    guard let steps = NavigationSteps.parse(instruction), let first = steps.first,
      steps.count == 1 || mode != .guide else {
      status = "Use up to six tab, zoom or scroll steps in Simulate or Take action."
      return
    }
    window = nil
    if steps.count > 1 {
      guard AXIsProcessTrusted(), let focused = focusedWindow() else {
        status = "Sequences need Accessibility and a focused window."
        return
      }
      window = focused
    }
    remaining = Array(steps.dropFirst())
    frameAfter = nil
    answer = ""
    tasks = TaskReceipts()
    guard let script = Bundle.main.url(forResource: "session", withExtension: "py") else {
      status = "Build with scripts/run.sh --studio."
      return
    }
    let child = Process()
    let packaged = Bundle.main.resourceURL?.appendingPathComponent("runtime/bin/python3.12")
    if let packaged, FileManager.default.isExecutableFile(atPath: packaged.path) {
      child.executableURL = packaged
    } else {
      child.executableURL = Bundle.main.bundleURL.deletingLastPathComponent()
        .appendingPathComponent("brain/bin/python")
    }
    child.arguments = ["-IB", script.path, request.spec]
    child.environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
    let pipe = Pipe()
    child.standardOutput = pipe
    child.standardError = FileHandle.nullDevice
    child.standardInput = FileHandle.nullDevice
    if request.hosted {
      guard let key = try? request.provider.key(), (1...4096).contains(key.utf8.count) else {
        status = "Save a personal " + request.provider.name + " key in provider settings."
        return
      }
      let input = Pipe()
      child.arguments?.append("--share-once")
      child.standardInput = input
      input.fileHandleForWriting.write(Data(key.utf8))
      input.fileHandleForWriting.closeFile()
    }
    child.terminationHandler = { [weak self] child in
      Task { @MainActor in
        guard let self, self.process === child else { return }
        self.stop("Local planner exited. Run scripts/run.sh --studio.")
      }
    }
    do { try child.run() } catch {
      status = "Install the planner with scripts/run.sh --studio."
      return
    }
    process = child
    active = true
    status = "Starting planner…"
    meter = request.receipt(nil)
    activity = []
    elapsed = nil
    watchTarget()
    timeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(15))
      if !Task.isCancelled { self?.stop("No frame. Check Screen Recording access and app visibility.") }
    }
    Task { [weak self] in
      let data = await Task.detached { pipe.fileHandleForReading.availableData }.value
      guard let self, self.process === child else { return }
      let address = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
      guard address.wholeMatch(of: /[0-9]+\/[a-zA-Z0-9_-]+/) != nil,
        let url = URL(string: "ws://127.0.0.1:" + address), !app.isTerminated
      else { stop("Local planner unavailable."); return }
      connect(url, request: request, instruction: first)
    }
  }

  private func connect(_ url: URL, request: PlannerRequest, instruction: String) {
    let mode = request.mode
    let overlay = OverlayController()
    self.overlay = overlay
    overlay.setVisibleToCapture(false)
    overlay.show()
    let session = ClientSession(
      config: Self.configuration(url: url, bundle: bundle, mode: mode), overlay: overlay)
    client = session
    session.events.frame = { [weak self, weak session] frame in
      guard let self, let session, client === session else { return }
      if ready {
        guard let frameAfter, frame.ts > frameAfter, !remaining.isEmpty else { return }
      }
      guard app.isActive, !app.isTerminated, !session.stopped else { stop("App changed. Request canceled."); return }
      if let window {
        guard let current = focusedWindow(), CFEqual(window, current) else {
          stop("Window changed. Remaining steps canceled.")
          return
        }
      }
      let next = ready ? remaining.removeFirst() : instruction
      frameAfter = nil
      ready = true
      timeout?.cancel()
      timeout = Task { [weak self] in
        try? await Task.sleep(for: .seconds(120))
        if !Task.isCancelled { self?.stop("Session timed out.") }
      }
      if mode == .background, next.lowercased().hasPrefix("type ") {
        guard let field = AXNode.application(pid: app.processIdentifier).focused,
          field.enabled, field.isText, !field.isSecure else {
          stop("Focus an editable, non-password field before typing.")
          return
        }
      }
      send(next)
    }
    session.events.disconnected = { [weak self, weak session] _ in
      guard let self, let session, client === session else { return }
      stop("Planner disconnected.")
    }
    session.events.log = { [weak self, weak session] line in
      guard let self, let session, client === session else { return }
      if line.contains("input tap unavailable") || line.contains("target app exited") {
        Task { @MainActor [weak self, weak session] in
          guard let self, let session, client === session else { return }
          stop("Target lost or Input Monitoring unavailable.")
        }
      }
    }
    session.events.task = { [weak self, weak session] task in
      guard let self, let session, client === session else { return }
      guard tasks.accept(task) else { return }
      if task.state == "done" {
        meter = request.receipt(task.notes?.last)
        if remaining.isEmpty {
          stop(answer.isEmpty ? (mode == .dryRun ? "Simulation complete." : "Planner finished. Check the result.") : answer)
        } else {
          frameAfter = session.clock.now()
          status = "Waiting for a fresh frame…"
        }
      } else if task.state == "stopped" {
        stop()
      } else {
        status = task.state.capitalized
      }
    }
    session.events.commandDone = { [weak self, weak session] command, result in
      guard let self, let session, client === session else { return }
      if let start = started {
        let d = start.duration(to: .now).components
        elapsed = Int(d.seconds * 1000 + d.attoseconds / 1_000_000_000_000_000)
        started = nil
      }
      let verb = command.line.split(separator: " ").first.map(String.init) ?? "Action"
      activity = Array((activity + [verb + " · " + result.via]).suffix(4))
      if !result.ok { stop("Action failed. Check the app before retrying.") }
    }
    session.events.say = { [weak self, weak session] answer in
      guard let self, let session, client === session else { return }
      self.answer = answer
      status = answer
    }
    session.events.error = { [weak self, weak session] error in
      guard let self, let session, client === session else { return }
      stop(request.hosted ? "Provider failed. Check your key and model ID." : String(error.message.prefix(280)))
    }
    session.start()
    overlay.model.onStop = { [weak self] in self?.stop() }
  }

  private func send(_ instruction: String) {
    guard ready, !instruction.isEmpty, !app.isTerminated else { return }
    if elapsed == nil { started = .now }
    status = "Working…"
    client?.sendText(instruction)
  }

  func stop(_ message: String = "Stopped. Check the app for actions already sent.") {
    lookup?.cancel()
    lookup = nil
    if local { hideControl?() }
    local = false
    confirmation = nil
    pendingControl = nil
    timeout?.cancel()
    if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
    activation = nil
    if let escape { NSEvent.removeMonitor(escape) }
    escape = nil
    let old = client
    client = nil
    old?.close()
    overlay?.hide()
    overlay = nil
    if let process, process.isRunning { process.terminate() }
    window = nil
    process = nil
    active = false
    ready = false
    status = message
  }
}
