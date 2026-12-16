import FreefallClient
import FreefallCore
import AppKit
import ApplicationServices
import Foundation

enum ControlError: LocalizedError {
  case permission, noWindow, ambiguous, notFound, incomplete, changed, unknownPress
  var errorDescription: String? {
    switch self {
    case .unknownPress: "Press outcome unknown. Check the app before retrying."
    case .permission: "Allow Accessibility to locate controls."
    case .noWindow: "This app has no focused window."
    case .ambiguous: "Several controls share that name. Nothing highlighted."
    case .notFound: "No visible button with that name. Try the full button label."
    case .incomplete: "Could not inspect the whole window. Try a smaller window."
    case .changed: "The window or control changed. Try again."
    }
  }
}

// Keep synchronous Accessibility calls off the command panel's UI thread.
actor ControlLocator {
  private let app: AXUIElement
  private var prepared: (change: ViewChange, window: AXUIElement, button: AXUIElement, snapshot: ElementSnapshot)?
  private var verified: (change: ViewChange, window: AXUIElement)?
  private var documentWindow: AXUIElement?
  private var controlApproval: (ControlRequest, ElementSnapshot)?
  private var listedWindow: AXUIElement?
  private var listed: [String: AXUIElement] = [:]
  private var target: (window: AXUIElement, element: AXUIElement, name: String, frame: CGRect)?

  init(pid: pid_t) {
    app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.25)
  }

  private func value(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else {
      return nil
    }
    return result
  }

  private func focusedWindow() throws -> AXUIElement {
    guard AXIsProcessTrusted() else { throw ControlError.permission }
    guard let window = value(app, "AXFocusedWindow"), CFGetTypeID(window) == AXUIElementGetTypeID()
    else { throw ControlError.noWindow }
    return window as! AXUIElement
  }

  private func frame(_ node: AXUIElement) -> CGRect? {
    var origin = CGPoint.zero
    var size = CGSize.zero
    guard let position = value(node, "AXPosition"), let dimensions = value(node, "AXSize"),
      CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID(),
      AXValueGetValue(position as! AXValue, .cgPoint, &origin),
      AXValueGetValue(dimensions as! AXValue, .cgSize, &size),
      size.width > 0, size.height > 0
    else { return nil }
    return CGRect(origin: origin, size: size)
  }

  private func names(_ node: AXUIElement) -> [String] {
    guard let role = value(node, "AXRole") as? String,
      ["AXButton", "AXRadioButton", "AXCheckBox", "AXPopUpButton", "AXMenuButton"].contains(role)
    else { return [] }
    return ["AXTitle", "AXDescription"].compactMap { key in
      guard let name = value(node, key) as? String else { return nil }
      let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? nil : trimmed
    }
  }

  private func matches(_ node: AXUIElement, _ label: String) -> Bool {
    names(node).contains { $0.caseInsensitiveCompare(label) == .orderedSame }
  }

  private func visible(_ node: AXUIElement, at rect: CGRect) -> Bool {
    var hit: AXUIElement?
    guard
      AXUIElementCopyElementAtPosition(app, Float(rect.midX), Float(rect.midY), &hit) == .success
    else { return false }
    for _ in 0..<5 {
      guard let element = hit else { break }
      if CFEqual(element, node) { return true }
      guard let parent = value(element, "AXParent"), CFGetTypeID(parent) == AXUIElementGetTypeID()
      else { break }
      hit = (parent as! AXUIElement)
    }
    return false
  }

  private func walk(_ window: AXUIElement, visit: (AXUIElement) throws -> Void) throws {
    var stack = [window]
    let deadline = ContinuousClock.now + .seconds(3)
    var count = 0
    while let node = stack.popLast() {
      try Task.checkCancellation()
      count += 1
      guard count <= 600, ContinuousClock.now < deadline else { throw ControlError.incomplete }
      try visit(node)
      var children: CFTypeRef?
      let result = AXUIElementCopyAttributeValue(node, "AXChildren" as CFString, &children)
      switch result {
      case .success: stack += children as? [AXUIElement] ?? []
      case .attributeUnsupported, .noValue: break
      default: throw ControlError.incomplete
      }
    }
  }

  func controls() throws -> [String] {
    let window = try focusedWindow()
    listedWindow = window
    listed = [:]
    var seen = Set<String>()
    var duplicates = Set<String>()
    var choices: [(String, CGRect)] = []
    try walk(window) { node in
      let labels = names(node)
      guard let name = labels.first, name.count <= 60,
        let bounds = frame(node), visible(node, at: bounds)
      else { return }
      for key in Set(labels.map { $0.lowercased() }) where !seen.insert(key).inserted {
        duplicates.insert(key)
      }
      listed[name] = node
      choices.append((name, bounds))
    }
    guard CFEqual(try focusedWindow(), window) else { throw ControlError.changed }
    return choices.filter { !duplicates.contains($0.0.lowercased()) }
      .sorted { ($0.1.minY, $0.1.minX) < ($1.1.minY, $1.1.minX) }.map { $0.0 }
  }

  func locate(_ label: String) throws -> CGRect {
    target = nil
    let window = try focusedWindow()
    try walk(window) { node in
      if matches(node, label), let bounds = frame(node), visible(node, at: bounds) {
        guard target == nil else {
          target = nil
          throw ControlError.ambiguous
        }
        target = (window, node, label, bounds)
      }
    }
    guard let target else { throw ControlError.notFound }
    if let listedWindow {
      guard CFEqual(window, listedWindow), let listedElement = listed[label],
        CFEqual(listedElement, target.element)
      else { throw ControlError.changed }
    }
    guard try valid() else { throw ControlError.changed }
    return target.frame
  }

  func valid() throws -> Bool {
    guard let target, CFEqual(try focusedWindow(), target.window),
      matches(target.element, target.name), frame(target.element) == target.frame
    else { return false }
    return visible(target.element, at: target.frame)
  }
}

extension ControlLocator {
  private struct ViewState {
    let window: AXUIElement
    let title: String
    let selected: FinderViewMode
    let buttons: [FinderViewMode: AXUIElement]
  }

  private func finderState() throws -> ViewState {
    var pid: pid_t = 0
    let window = try focusedWindow()
    guard AXUIElementGetPid(app, &pid) == .success,
      NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.finder",
      value(app, "AXFrontmost") as? Bool == true,
      value(window, "AXIdentifier") as? String == "FinderWindow",
      let title = value(window, "AXTitle") as? String, !title.isEmpty,
      let children = value(window, "AXChildren") as? [AXUIElement],
      let toolbar = children.first(where: { value($0, "AXRole") as? String == "AXToolbar" })
    else { throw ControlError.changed }
    var buttons: [FinderViewMode: AXUIElement] = [:]
    var selected: [FinderViewMode] = []
    var stack = [toolbar]
    while let node = stack.popLast() {
      try Task.checkCancellation()
      if let role = value(node, "AXRole") as? String,
        ["AXToolbar", "AXGroup", "AXRadioGroup"].contains(role)
      {
        stack += value(node, "AXChildren") as? [AXUIElement] ?? []
        continue
      }
      guard value(node, "AXRole") as? String == "AXRadioButton",
        let mode = FinderViewMode.allCases.first(where: { matches(node, $0.label) })
      else { continue }
      guard buttons[mode] == nil, let active = value(node, "AXValue") as? Bool else {
        throw ControlError.ambiguous
      }
      buttons[mode] = node
      if active { selected.append(mode) }
    }
    guard selected.count == 1, let current = selected.first else { throw ControlError.notFound }
    return ViewState(window: window, title: title, selected: current, buttons: buttons)
  }

  func prepareView(_ mode: FinderViewMode, restoring receipt: ViewChange? = nil) throws
    -> ViewChange?
  {
    prepared = nil
    let state = try finderState()
    if let receipt {
      guard let verified, verified.change == receipt, CFEqual(verified.window, state.window),
        state.title == receipt.title, state.selected == receipt.to, mode == receipt.from
      else { throw ControlError.changed }
    }
    guard state.selected != mode else { return nil }
    guard let button = state.buttons[mode], button.supportsPress,
      let bounds = frame(button), visible(button, at: bounds)
    else { throw ControlError.notFound }
    let change = ViewChange(title: state.title, from: state.selected, to: mode, frame: bounds)
    guard let snapshot = ElementReader.snapshot(AXNode(button)) else { throw ControlError.changed }
    prepared = (change, state.window, button, snapshot)
    return change
  }

  private func checkedButton(_ change: ViewChange) throws -> AXUIElement {
    guard let pending = prepared, pending.change == change else { throw ControlError.changed }
    let state = try finderState()
    guard CFEqual(state.window, pending.window), state.title == change.title,
      state.selected == change.from, let button = state.buttons[change.to],
      CFEqual(button, pending.button), frame(button) == change.frame,
      visible(button, at: change.frame), value(button, "AXEnabled") as? Bool == true,
      button.supportsPress, CFEqual(try focusedWindow(), pending.window),
      value(app, "AXFrontmost") as? Bool == true
    else { throw ControlError.changed }
    return button
  }

  func checkView(_ change: ViewChange) throws {
    _ = try checkedButton(change)
  }

  func applyView(_ change: ViewChange) async throws -> Bool {
    let button = try checkedButton(change)
    guard let pending = prepared else { throw ControlError.changed }
    prepared = nil
    try Task.checkCancellation()
    verified = nil
    // A timeout can still mean Finder received the press. Never send it twice.
    let executor = FreefallClient.Executor(
      mode: .background, targetApp: "com.apple.finder", poster: AXOnlyPoster())
    try Task.checkCancellation()
    _ = executor.executeElement(
      .pressElement(n: 1), node: AXNode(button), expected: pending.snapshot, mapping: nil)
    return await Task {
      for _ in 0..<12 {
        if let after = try? finderState(), CFEqual(after.window, pending.window),
          after.title == change.title, after.selected == change.to
        {
          verified = (change, after.window)
          return true
        }
        try? await Task.sleep(for: .milliseconds(50))
      }
      return false
    }.value
  }
}

extension ControlLocator {
  private func selectedFiles(_ window: AXUIElement) throws -> [FinderTarget] {
    guard let urls = FinderSelection.selectedURLs(window), !urls.isEmpty else {
      throw ControlError.notFound
    }
    let files = try urls.map { url in
      guard url.isFileURL, let path = FinderTarget.canonical(url),
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
        let file = try? FinderTarget(URL(fileURLWithPath: path)),
        (try? file.url.resourceValues(forKeys: [.isAliasFileKey]).isAliasFile) == false
      else { throw ControlError.notFound }
      return file
    }
    guard Set(files).count == files.count else { throw ControlError.ambiguous }
    return files.sorted { $0.url.path < $1.url.path }
  }

  func selectedDocuments(multiple: Bool) throws -> [DocumentOpen] {
    let window = try focusedWindow()
    let files = try selectedFiles(window)
    let proposals = files.compactMap(DocumentOpen.init)
    guard multiple || files.count == 1, proposals.count == files.count,
      CFEqual(try focusedWindow(), window)
    else { throw ControlError.notFound }
    documentWindow = window
    return proposals
  }

  func validateSelection(_ proposals: [DocumentOpen]) throws {
    guard let documentWindow, CFEqual(try focusedWindow(), documentWindow),
      try selectedFiles(documentWindow) == proposals.map(\.file),
      CFEqual(try focusedWindow(), documentWindow), value(app, "AXFrontmost") as? Bool == true
    else { throw ControlError.changed }
  }
}

struct ControlRequest: Equatable, Sendable {
  let labels: Set<String>
  let role: String?
  let field: String?

  init?(_ text: String) {
    let words = text.lowercased().split(separator: " ").map(String.init)
    guard words.count >= 2, ["click", "press", "select", "open"].contains(words[0]) else { return nil }
    var parts = Array(words.dropFirst())
    if parts.first == "the" { parts.removeFirst() }
    if let i = parts.firstIndex(of: "next"), i > 1, parts[i - 1] == "button",
       parts[i...].starts(with: ["next", "to", "the"]), parts.last == "field", i + 4 < parts.count {
      field = parts[(i + 3)...].dropLast().joined(separator: " ")
      parts = Array(parts.prefix(i))
    } else { field = nil }
    let roles = ["button": "AXButton", "link": "AXLink"]
    role = parts.last.flatMap { roles[$0] }
    if role != nil { parts.removeLast() }
    guard !parts.isEmpty, words[0] != "open" || role != nil || parts.last == "result" else { return nil }
    var names = Set([parts.joined(separator: " ")])
    let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"]
    if parts.count > 1, let index = ordinals.firstIndex(of: parts[0]) {
      names.insert(parts.dropFirst().joined(separator: " ") + " " + String(index + 1))
    }
    labels = names
  }
}

extension ControlLocator {
  func previewControl(_ request: ControlRequest) throws -> (String, CGRect) {
    controlApproval = nil
    target = nil
    let window = try focusedWindow()
    var fields: [CGRect] = []
    try walk(window) { element in
      let node = AXNode(element)
      let role = node.role
      if let field = request.field, role == "AXTextField", !node.isSecure,
        [node.title, node.label, node.value ?? ""].contains(where: { $0.lowercased() == field }),
        let rect = frame(element), visible(element, at: rect) {
        fields.append(rect)
      }
      guard ["AXButton", "AXLink"].contains(role), request.role == nil || role == request.role,
        let label = [node.title, node.label].first(where: { request.labels.contains($0.lowercased()) }),
        let rect = frame(element), visible(element, at: rect) else { return }
      guard target == nil else { throw ControlError.ambiguous }
      target = (window, element, label, rect)
    }
    guard let target else { throw ControlError.notFound }
    guard CFEqual(try focusedWindow(), window),
      value(target.element, "AXEnabled") as? Bool == true else { throw ControlError.changed }
    if request.field != nil {
      guard fields.count == 1, let field = fields.first,
        abs(field.midY - target.frame.midY) < min(field.height, target.frame.height) / 2,
        min(abs(field.maxX - target.frame.minX), abs(target.frame.maxX - field.minX)) <= 24
      else { throw ControlError.notFound }
    }
    guard let snapshot = ElementReader.snapshot(AXNode(target.element)), snapshot.enabled
    else { throw ControlError.changed }
    controlApproval = (request, snapshot)
    return (target.name, target.frame)
  }

  func pressControl(_ request: ControlRequest) throws {
    defer {
      target = nil
      controlApproval = nil
    }
    guard let prior = target, let approval = controlApproval, approval.0 == request
    else { throw ControlError.changed }
    _ = try previewControl(request)
    guard approval.1 == controlApproval?.1 else { throw ControlError.changed }
    guard let target, CFEqual(prior.window, target.window), CFEqual(prior.element, target.element),
      prior.name == target.name, prior.frame == target.frame,
      visible(target.element, at: target.frame) else { throw ControlError.changed }
    try Task.checkCancellation()
    guard AXUIElementPerformAction(target.element, kAXPressAction as CFString) == .success
    else { throw ControlError.unknownPress }
  }
}

struct ControlSequence: Sendable {
  let requests: [ControlRequest]

  init?(_ text: String) {
    let commands = text.lowercased().hasPrefix("steps:")
      ? text.dropFirst(6).components(separatedBy: ";") : [text]
    guard (1...6).contains(commands.count) else { return nil }
    requests = commands.compactMap(ControlRequest.init)
    guard requests.count == commands.count else { return nil }
  }

  struct Press: Sendable {
    let locator: ControlLocator
    let request: ControlRequest
    let name: String
    let frame: CGRect
  }

  func prepare(pid: pid_t) async throws -> [Press] {
    var steps: [Press] = []
    for request in requests {
      try Task.checkCancellation()
      let locator = ControlLocator(pid: pid)
      let (name, rect) = try await locator.previewControl(request)
      steps.append(Press(locator: locator, request: request, name: name, frame: rect))
    }
    return steps
  }
}
