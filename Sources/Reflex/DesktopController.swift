import SwiftUI

enum DesktopCommand: Equatable {
  case insert(String)
  case view(FinderViewMode)
  case openSelection(multiple: Bool)
  case controls
  case show(String)
  case switchTo(String)

  init?(_ input: String) {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if let verb = text.split(whereSeparator: { $0.isWhitespace }).first,
      ["type", "insert"].contains(verb.lowercased())
    {
      self = .insert(String(text.dropFirst(verb.count).drop(while: { $0.isWhitespace })))
      return
    }
    if ["open selected files", "open these files"].contains(
      text.lowercased().trimmingCharacters(in: .punctuationCharacters))
    {
      self = .openSelection(multiple: true)
      return
    }
    if ["open selected file", "open selection", "open this file"].contains(
      text.lowercased().trimmingCharacters(in: .punctuationCharacters))
    {
      self = .openSelection(multiple: false)
      return
    }
    if let mode = FinderViewMode(command: text) {
      self = .view(mode)
      return
    }
    if text.lowercased() == "show controls" {
      self = .controls
      return
    }
    for prefix in ["switch to ", "show ", "highlight "] where text.lowercased().hasPrefix(prefix) {
      let name = text.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty else { return nil }
      self = prefix == "switch to " ? .switchTo(name) : .show(name)
      return
    }
    return nil
  }
}

private class CommandPanel: NSPanel {
  override var canBecomeKey: Bool { true }
}

@MainActor
final class DesktopController: NSObject, ObservableObject, NSWindowDelegate {
  var route: ((CommandRoute, String) -> Void)?
  var shortcut = ""
  @Published private(set) var thinking = false
  @Published private(set) var suggestion: String?
  @Published private(set) var status = ""
  @Published private(set) var target: NSRunningApplication?
  @Published private(set) var needsAccess = false
  private(set) var source: NSRunningApplication?
  let voice = Voice()
  private var panel: NSPanel?
  private var agent: AgentSession?

  func openAgent(_ prompt: String) {
    guard let panel, let source, source != .current, let bundle = source.bundleIdentifier else {
      status = "Open Reflex over the app you want to use."
      return
    }
    reset()
    let session = AgentSession(app: source, bundle: bundle)
    session.showControl = { [weak self] rect, name in self?.highlight(rect, name: name) }
    session.hideControl = { [weak self] in self?.clearHint() }
    agent = session
    let view = AgentView(agent: session, voice: voice, close: { [weak self] in self?.close() },
      prompt: prompt)
    let host = NSHostingView(rootView: view)
    host.sizingOptions = []
    panel.contentView = host
    resize(height: 406)
  }
  @Published private(set) var controls: [String] = []
  @Published private(set) var showing = false
  @Published private(set) var guide: Guide?
  @Published private(set) var documents: [DocumentOpen] = []
  @Published private(set) var openingIndex: Int?
  @Published private(set) var insertion: TextInsertion?
  @Published private(set) var pendingView: ViewChange?
  @Published private(set) var viewReceipt: ViewChange?
  private var viewLocator: ControlLocator?
  private var guideLocator: ControlLocator?
  private var caption: NSPanel?
  private var ring: NSPanel?
  private var lookup: Task<Void, Never>?
  private var toast: NSPanel?
  private var verifying = false
  private let workspace = NSWorkspace.shared

  func requestSelectionReview() {
    guard panel == nil, !verifying,
      workspace.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    else { return }
    toggle()
    preview("Open selected files", agentRequest: true)
  }

  func toggle(guideFor app: NSRunningApplication? = nil) {
    if panel != nil {
      close()
      return
    }
    guard !verifying, let front = workspace.frontmostApplication else { return }
    source = front
    status = ""
    toast?.orderOut(nil)
    let window = CommandPanel(
      contentRect: CGRect(x: 0, y: 0, width: 560, height: 64),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    window.title = "Reflex Commands"
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.isMovableByWindowBackground = true
    window.hidesOnDeactivate = false
    window.level = .floating
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    let host = NSHostingView(rootView: DesktopView(desktop: self, voice: voice, guideFor: app))
    host.sizingOptions = []
    window.contentView = host
    window.delegate = self
    panel = window
    let screen =
      NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    if let area = screen?.visibleFrame {
      window.setFrameOrigin(
        CGPoint(x: area.midX - window.frame.width / 2, y: area.maxY - window.frame.height - 12))
    }
    window.makeKeyAndOrderFront(nil)
  }

  func windowDidResignKey(_ notification: Notification) {
    if notification.object as? NSPanel === panel && agent == nil && openingIndex == nil { close() }
  }

  func close() {
    agent?.stop()
    agent = nil
    reset()
    let window = panel
    panel = nil
    window?.orderOut(nil)
    window?.contentView = nil
    source = nil
  }

  func reset() {
    voice.cancel()
    guide = nil
    documents = []
    openingIndex = nil
    clearHint()
    suggestion = nil
    thinking = false
    insertion = nil
    pendingView = nil
    viewReceipt = nil
    viewLocator = nil
    guideLocator = nil
    controls = []
    target = nil
    needsAccess = false
    status = ""
  }

  private func clearHint() {
    lookup?.cancel()
    lookup = nil
    showing = false
    caption?.orderOut(nil)
    caption = nil
    ring?.orderOut(nil)
    ring = nil
  }

  private func matchingApp(_ name: String) -> NSRunningApplication? {
    let matches = workspace.runningApplications.filter {
      !$0.isTerminated && $0.activationPolicy == .regular
        && $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
    }
    return matches.count == 1 ? matches[0] : nil
  }

  var suggestedSwitch: String? {
    for app in [
      "Finder", "Calculator", "Safari", NSRunningApplication.current.localizedName ?? "Reflex",
    ] {
      if let match = matchingApp(app), match != source { return "Switch to " + app }
    }
    return nil
  }

  private var current: Bool {
    guard let source else { return false }
    return !source.isTerminated && source == workspace.frontmostApplication
  }

  func submit(_ input: String, useModel: Bool) {
    reset()
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    if let destination = CommandRoute(text) {
      if destination == .desktop { preview(text) } else { route?(destination, text) }
      return
    }
    guard useModel else {
      status = "Try Find, Switch to, Highlight, Start, Replay or Move."
      return
    }
    thinking = true
    status = "Interpreting on this Mac…"
    let start = ContinuousClock.now
    lookup = Task {
      do {
        let result = try await CommandRouter.suggest(text)
        try Task.checkCancellation()
        thinking = false
        guard let result else {
          status = "I couldn’t identify one action. Try naming the app or file."
          return
        }
        suggestion = result
        let duration = start.duration(to: .now).components
        status =
          "Ollama · \(duration.seconds*1000+duration.attoseconds/1_000_000_000_000_000) ms · Review before continuing."
      } catch {
        guard !Task.isCancelled else { return }
        thinking = false
        status = "Local model unavailable. Try a direct command or start Ollama."
      }
    }
  }

  func preview(_ text: String, agentRequest: Bool = false) {
    let previous = guideLocator
    let choices = controls
    reset()
    guard current, let source else {
      status = "App changed. Reopen Reflex."
      return
    }
    let command = DesktopCommand(text)
    switch command {
    case .insert(let content):
      guard TextInsertion.valid(content) else {
        status = "Type one line of up to 120 characters."
        return
      }
      guard source.bundleIdentifier == "com.apple.TextEdit" else {
        status = "Open a .txt file in TextEdit and place the cursor at the end."
        return
      }
      guard AXIsProcessTrusted() else {
        needsAccess = true
        status = "Allow Accessibility to insert text."
        return
      }
      let proposal = TextInsertion(pid: source.processIdentifier, text: content)
      thinking = true
      status = "Checking TextEdit…"
      lookup = Task {
        let url = try? await proposal.preview()
        guard !Task.isCancelled else { return }
        thinking = false
        guard current, let url else {
          status = "Place the cursor at the end of a saved .txt file in TextEdit."
          return
        }
        insertion = proposal
        status = "Append to " + url.lastPathComponent + " · TextEdit"
      }
    case .openSelection(let multiple):
      guard source.bundleIdentifier == "com.apple.finder" else {
        status = "Select a file in Finder, then reopen Reflex."
        return
      }
      let locator = ControlLocator(pid: source.processIdentifier)
      status = "Reading Finder selection…"
      lookup = Task {
        do {
          let selected = try await locator.selectedDocuments(multiple: multiple)
          try Task.checkCancellation()
          guard current else { throw ControlError.changed }
          viewLocator = locator
          documents = selected
          status =
            selected.count == 1
            ? selected[0].file.url.deletingLastPathComponent().path
            : "Review all files · Open in this order"
          if agentRequest { status = "Agent request · " + status }
          while true {
            try await Task.sleep(for: .milliseconds(400))
            try await locator.validateSelection(selected)
          }
        } catch {
          guard !Task.isCancelled else { return }
          let stale = !documents.isEmpty
          reset()
          needsAccess = (error as? ControlError) == .permission
          status =
            needsAccess
            ? error.localizedDescription
            : stale
              ? "Selection changed. Preview again."
              : "Select supported files in Finder icon view (TXT, PDF, PNG or JPEG)."
        }
      }
    case .view(let mode):
      guard source.bundleIdentifier == "com.apple.finder" else {
        status = "Open a Finder window and press \(shortcut) to change its view."
        return
      }
      prepareView(mode, using: ControlLocator(pid: source.processIdentifier))
    case .switchTo(let name):
      guard let match = matchingApp(name) else {
        status = "Use the full name of one open app."
        return
      }
      guard match != source else {
        status = "Already in \(name)."
        return
      }
      target = match
      status =
        "Leave \(source.localizedName ?? "this app") and bring \(match.localizedName ?? name) forward?"
    case .show, .controls:
      guard source != NSRunningApplication.current else {
        status = "Press \(shortcut) in another app to explore its controls."
        return
      }
      status = "Looking in \(source.localizedName ?? "this window")…"
      let locator = previous ?? ControlLocator(pid: source.processIdentifier)
      lookup = Task {
        do {
          try Task.checkCancellation()
          guard case .show(let name) = command else {
            let choices = try await locator.controls()
            try Task.checkCancellation()
            guard current else { throw ControlError.changed }
            guideLocator = locator
            controls = choices
            status =
              choices.isEmpty
              ? "No uniquely named buttons visible."
              : "\(source.localizedName ?? "Window") · Choose a button to highlight"
            return
          }
          if previous != nil || name.lowercased().contains(" then ") {
            let available = previous != nil ? choices : try await locator.controls()
            try Task.checkCancellation()
            guard current else { throw ControlError.changed }
            guard
              let plan = Guide(
                available: available, startingAt: name, sequence: previous == nil)
            else {
              status = "Choose unique button names from Show controls."
              return
            }
            guideLocator = locator
            guide = plan
            point(plan.name, using: locator)
          } else {
            point(name, using: locator)
          }
        } catch {
          guard !Task.isCancelled else { return }
          reset()
          status = error.localizedDescription
          needsAccess = (error as? ControlError) == .permission
        }
      }
    case nil: status = "Try “Show Search” or “Switch to Finder”."
    }
  }

  func confirmInsertion(_ proposal: TextInsertion) {
    guard insertion === proposal, current, !thinking else { return }
    insertion = nil
    thinking = true
    status = "Checking document and cursor…"
    let anchor = panel?.frame
    lookup = Task {
      let verified = try? await proposal.insert()
      if Task.isCancelled {
        if let verified {
          showReceipt(
            verified ? "Text inserted in TextEdit." : "Check TextEdit. Insertion unverified.",
            at: anchor)
        }
        return
      }
      thinking = false
      switch verified {
      case .some(true): status = "Verified in TextEdit. Reflex didn’t save the file."
      case .some(false): status = "Check TextEdit. Couldn’t verify the insertion."
      case nil: status = "Document or cursor changed. Nothing inserted."
      }
    }
  }

  func confirmDocuments(_ proposals: [DocumentOpen]) {
    guard !proposals.isEmpty, documents == proposals, !thinking, let locator = viewLocator else {
      return
    }
    clearHint()
    thinking = true
    status = "Checking selection…"
    lookup = Task {
      do {
        try await locator.validateSelection(proposals)
        try Task.checkCancellation()
        guard current else { throw ControlError.changed }
      } catch {
        guard !Task.isCancelled else { return }
        reset()
        status = "Selection changed. Nothing opened."
        return
      }
      let anchor = panel?.frame
      let start = ContinuousClock.now
      var result = ""
      for (index, proposal) in proposals.enumerated() {
        guard !Task.isCancelled else { return }
        openingIndex = index
        status = "Opening \(index+1) of \(proposals.count) · \(proposal.app)"
        let outcome = await proposal.openAndVerify()
        guard !Task.isCancelled else { return }
        result = outcome.message
        if !outcome.verified {
          if proposals.count > 1 { result = "\(index) verified. " + result }
          break
        }
        if proposals.count > 1 {
          let elapsed = start.duration(to: .now).components
          result =
            "Verified \(index+1) files · \(elapsed.seconds*1000+elapsed.attoseconds/1_000_000_000_000_000) ms"
        }
      }
      lookup = nil
      close()
      showReceipt(result, at: anchor)
    }
  }

  private func prepareView(
    _ mode: FinderViewMode, using locator: ControlLocator, restoring receipt: ViewChange? = nil
  ) {
    status = "Checking Finder…"
    lookup = Task {
      do {
        let change = try await locator.prepareView(mode, restoring: receipt)
        try Task.checkCancellation()
        guard current else { throw ControlError.changed }
        guard let change else {
          status = "Finder is already in \(mode.label)."
          return
        }
        viewLocator = locator
        pendingView = change
        status = "Finder · \(change.title)"
        highlight(change.frame, name: "Use " + mode.label)
        while true {
          try await Task.sleep(for: .milliseconds(400))
          try await locator.checkView(change)
        }
      } catch {
        guard !Task.isCancelled else { return }
        if pendingView != nil {
          reset()
          status = "Finder changed. Preview again."
          return
        }
        needsAccess = (error as? ControlError) == .permission
        status =
          needsAccess
          ? error.localizedDescription
          : "Can’t verify this Finder window. Check the toolbar and try again."
      }
    }
  }

  func restoreView(_ receipt: ViewChange) {
    guard receipt == viewReceipt, let locator = viewLocator, current else { return }
    reset()
    prepareView(receipt.from, using: locator, restoring: receipt)
  }

  func confirmView(_ change: ViewChange) {
    guard change == pendingView, let locator = viewLocator else { return }
    clearHint()
    pendingView = nil
    let anchor = panel?.frame
    thinking = true
    status = "Checking \(change.to.label) in Finder…"
    lookup = Task {
      defer { if !Task.isCancelled { thinking = false } }
      do {
        try Task.checkCancellation()
        guard current else { throw ControlError.changed }
        let applied = try await locator.applyView(change)
        if Task.isCancelled {
          showReceipt(
            applied ? "Finder changed to " + change.to.label : "Check Finder. Result unverified.",
            at: anchor)
          return
        }
        guard applied else {
          status = "Couldn’t verify the result. Check Finder before trying again."
          return
        }
        viewReceipt = change
        status = "Verified · \(change.title) is in \(change.to.label)."
      } catch {
        guard !Task.isCancelled else { return }
        status = "Finder changed. No press sent. Preview again."
      }
    }
  }

  func follow(_ input: String) {
    guard var plan = guide, let locator = guideLocator else { return }
    if ["stop", "cancel", "done"].contains(Guide.normalized(input)) {
      reset()
      return
    }
    guard plan.move(input) else {
      status = "Try Next, Back, Repeat or a button name."
      return
    }
    guide = plan
    point(plan.name, using: locator)
  }

  private func point(_ name: String, using locator: ControlLocator) {
    clearHint()
    status = "Looking for “\(name)”…"
    lookup = Task {
      do {
        guard current else { throw ControlError.changed }
        try Task.checkCancellation()
        let rect = try await locator.locate(name)
        try Task.checkCancellation()
        guard current else { throw ControlError.changed }
        highlight(rect, name: name)
        showing = true
        if let guide {
          let next = guide.index + 1
          status =
            next < guide.steps.count
            ? "Showing this button. Next is " + guide.steps[next]
            : "Showing the last button. Choose Back or Stop."
        } else {
          status = "Showing “\(name)” · Click it yourself to use it."
        }
        for _ in 0..<(guide == nil ? 30 : 300) {
          try await Task.sleep(for: .milliseconds(200))
          guard current, try await locator.valid() else { throw ControlError.changed }
        }
        try Task.checkCancellation()
        reset()
      } catch {
        guard !Task.isCancelled else { return }
        reset()
        status = error.localizedDescription
        needsAccess = (error as? ControlError) == .permission
      }
    }
  }

  func confirm(guide: Bool = false) {
    guard let target, let name = target.localizedName, current, !target.isTerminated,
      matchingApp(name) == target, let url = target.bundleURL
    else {
      reset()
      status = "App changed. Preview again."
      return
    }
    let anchor = panel?.frame
    verifying = true
    close()
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = false
    config.promptsUserIfNeeded = false
    config.activates = true
    workspace.openApplication(at: url, configuration: config, completionHandler: nil)
    // Bound verification even if the destination never responds to Launch Services.
    Task {
      defer { verifying = false }
      for _ in 0..<20 {
        if !target.isTerminated && workspace.frontmostApplication == target {
          if guide {
            verifying = false
            toggle(guideFor: target)
            return
          }
          showReceipt("Switched to \(name)", at: anchor)
          return
        }
        try? await Task.sleep(for: .milliseconds(50))
      }
      showReceipt("Couldn’t verify the switch to \(name).", at: anchor)
    }
  }

  func resize(height: CGFloat) {
    guard let panel else { return }
    let frame = panel.frame
    panel.setFrame(
      CGRect(
        x: frame.minX,
        y: max(panel.screen?.visibleFrame.minY ?? frame.minY - height, frame.maxY - height),
        width: frame.width, height: height), display: true)
  }

  func showReceipt(_ message: String, at anchor: CGRect?) {
    guard let anchor else { return }
    let view = NSHostingView(
      rootView: Text(message).font(.headline).lineLimit(1).truncationMode(.middle).frame(
        maxWidth: 510
      ).fixedSize().foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.vertical, 10).background(
          Color.black.opacity(0.9), in: Capsule()))
    let size = view.fittingSize
    let note = NSPanel(
      contentRect: CGRect(
        x: anchor.midX - size.width / 2, y: anchor.maxY - size.height, width: size.width,
        height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    note.backgroundColor = .clear
    note.isOpaque = false
    note.ignoresMouseEvents = true
    note.hidesOnDeactivate = false
    note.level = .floating
    note.contentView = view
    note.orderFrontRegardless()
    toast = note
    Task {
      try? await Task.sleep(for: .seconds(2))
      note.orderOut(nil)
      if toast === note { toast = nil }
    }
  }

  private func highlight(_ rect: CGRect, name: String) {
    guard let primary = NSScreen.screens.first else { return }
    var frame = rect.insetBy(dx: -5, dy: -5)
    frame.origin.y = primary.frame.maxY - frame.maxY
    if let panel, panel.frame.intersects(frame), let area = panel.screen?.visibleFrame {
      let y = frame.midY < area.midY ? area.maxY - panel.frame.height - 16 : area.minY + 16
      panel.setFrameOrigin(CGPoint(x: panel.frame.minX, y: y))
    }
    let outline = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    outline.backgroundColor = .clear
    outline.isOpaque = false
    outline.hasShadow = false
    outline.ignoresMouseEvents = true
    outline.hidesOnDeactivate = false
    outline.level = .floating
    outline.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    outline.contentView?.wantsLayer = true
    outline.contentView?.layer?.borderColor =
      NSColor(srgbRed: 0.41, green: 0.95, blue: 0.81, alpha: 1).cgColor
    outline.contentView?.layer?.borderWidth = 3
    outline.contentView?.layer?.cornerRadius = 9
    outline.orderFrontRegardless()
    ring = outline
    guard
      let area = NSScreen.screens.first(where: {
        $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
      })?.visibleFrame
    else { return }
    let label = NSHostingView(
      rootView:
        Label(guide.map { "\($0.progress)  ·  " + name } ?? name, systemImage: "scope").font(
          .system(size: 14, weight: .semibold)
        )
        .lineLimit(1).frame(maxWidth: 240).fixedSize().padding(.horizontal, 13).padding(
          .vertical, 7
        )
        .foregroundStyle(Color(red: 0.03, green: 0.11, blue: 0.15))
        .background(Color(red: 0.41, green: 0.95, blue: 0.81), in: Capsule()))
    let size = label.fittingSize
    let x = min(max(area.minX + 6, frame.midX - size.width / 2), area.maxX - size.width - 6)
    for y in [frame.minY - size.height - 8, frame.maxY + 8] {
      let bounds = CGRect(origin: CGPoint(x: x, y: y), size: size)
      guard area.contains(bounds), panel?.frame.intersects(bounds) != true else { continue }
      let tag = NSPanel(
        contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
        defer: false)
      tag.title = "Reflex Guide"
      tag.isOpaque = false
      tag.backgroundColor = .clear
      tag.ignoresMouseEvents = true
      tag.hidesOnDeactivate = false
      tag.level = .floating
      tag.collectionBehavior = outline.collectionBehavior
      tag.contentView = label
      tag.orderFrontRegardless()
      caption = tag
      break
    }
  }
}
