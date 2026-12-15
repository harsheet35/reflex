import SwiftUI

enum DesktopCommand: Equatable {
  case show(String)
  case switchTo(String)

  init?(_ input: String) {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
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
  @Published private(set) var status = ""
  @Published private(set) var target: NSRunningApplication?
  @Published private(set) var needsAccess = false
  private(set) var source: NSRunningApplication?
  let voice = Voice()
  private var panel: NSPanel?
  private var ring: NSPanel?
  private var lookup: Task<Void, Never>?
  private var receipt: String?
  private var verifying = false
  private let workspace = NSWorkspace.shared

  func toggle() {
    if panel != nil {
      close()
      return
    }
    guard !verifying, let front = workspace.frontmostApplication else { return }
    source = front
    status = receipt ?? "Highlight a button or switch to an open app."
    receipt = nil
    let window = CommandPanel(
      contentRect: CGRect(x: 0, y: 0, width: 560, height: 190),
      styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView], backing: .buffered,
      defer: false)
    window.title = "Reflex Desktop"
    window.titlebarSeparatorStyle = .none
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isMovableByWindowBackground = true
    window.hidesOnDeactivate = false
    window.level = .floating
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.contentView = NSHostingView(rootView: DesktopView(desktop: self, voice: voice))
    window.delegate = self
    panel = window
    let screen =
      NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    if let area = screen?.visibleFrame {
      window.setFrameOrigin(CGPoint(x: area.midX - window.frame.width / 2, y: area.minY + 48))
    }
    window.makeKeyAndOrderFront(nil)
  }

  func windowDidResignKey(_ notification: Notification) {
    if notification.object as? NSPanel === panel { close() }
  }

  func close() {
    reset()
    let window = panel
    panel = nil
    window?.orderOut(nil)
    window?.contentView = nil
    source = nil
  }

  func reset() {
    voice.cancel()
    lookup?.cancel()
    lookup = nil
    ring?.orderOut(nil)
    ring = nil
    target = nil
    needsAccess = false
    status = "Highlight a button or switch to an open app."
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

  func preview(_ text: String) {
    reset()
    guard current, let source else {
      status = "App changed. Reopen Desktop."
      return
    }
    switch DesktopCommand(text) {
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
    case .show(let name):
      guard source != NSRunningApplication.current else {
        status = "Press ⌃⌥⌘K inside another app to highlight a button."
        return
      }
      status = "Looking for “\(name)”…"
      let locator = ControlLocator(pid: source.processIdentifier)
      lookup = Task {
        do {
          let rect = try await locator.locate(name)
          try Task.checkCancellation()
          guard current else { throw ControlError.changed }
          highlight(rect)
          status = "Showing “\(name)” for 6 seconds. Click it yourself to use it."
          for _ in 0..<30 {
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
    case nil: status = "Try “Show Search” or “Switch to Finder”."
    }
  }

  func confirm() {
    guard let target, let name = target.localizedName, current, !target.isTerminated,
      matchingApp(name) == target, let url = target.bundleURL
    else {
      reset()
      status = "App changed. Preview again."
      return
    }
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
          receipt = "Switched to \(name)."
          return
        }
        try? await Task.sleep(for: .milliseconds(50))
      }
      receipt = "Couldn’t verify the switch to \(name)."
    }
  }

  private func highlight(_ rect: CGRect) {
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
    outline.contentView?.layer?.borderColor = NSColor.systemTeal.cgColor
    outline.contentView?.layer?.borderWidth = 4
    outline.contentView?.layer?.cornerRadius = 9
    outline.orderFrontRegardless()
    ring = outline
  }
}
