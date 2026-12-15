import AppKit

struct DocumentOpen: Equatable, Sendable {
  let id = UUID()
  let file: FinderTarget
  let app: String
  private var application: URL { URL(fileURLWithPath: "/System/Applications/" + app + ".app") }

  init?(_ file: FinderTarget) {
    switch file.url.pathExtension.lowercased() {
    case "txt": app = "TextEdit"
    case "pdf", "png", "jpg", "jpeg": app = "Preview"
    default: return nil
    }
    self.file = file
  }

  var unchanged: Bool { (try? FinderTarget(file.url)) == file }

  // Adapted from Freefall's Executor.performOpen and AXNode.attr (MIT, see ThirdParty).
  @MainActor
  func open() async -> String { await openAndVerify().message }

  @MainActor
  func openAndVerify() async -> (verified: Bool, message: String) {
    guard unchanged, !Task.isCancelled else { return (false, "File changed. Nothing opened.") }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    config.promptsUserIfNeeded = false
    do {
      let destination = try await NSWorkspace.shared.open(
        [file.url], withApplicationAt: application, configuration: config)
      guard destination.bundleURL?.path == application.path else {
        return (false, "Could not verify the destination app.")
      }
      let pid = destination.processIdentifier
      let deadline = ContinuousClock.now + .seconds(4)
      while ContinuousClock.now < deadline {
        if destination.isActive, await matchesDocument(pid), destination.isActive {
          return (true, "Verified · " + file.url.lastPathComponent + " in " + app)
        }
        try await Task.sleep(for: .milliseconds(100))
      }
    } catch { return (false, "Opening could not be confirmed. Check " + app + ".") }
    return (false, "Couldn’t verify the document. Check " + app + " before trying again.")
  }

  private func matchesDocument(_ pid: pid_t) async -> Bool {
    let application = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(application, 0.25)
    guard let window = application.focusedDocumentWindow,
      let raw = window.documentURL, raw.isFileURL,
      FinderTarget.canonical(raw) == file.url.path, unchanged,
      let current = application.focusedDocumentWindow
    else { return false }
    return CFEqual(window, current)
  }
}

extension AXUIElement {
  fileprivate func attr(_ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let err = AXUIElementCopyAttributeValue(self, name as CFString, &value)
    return err == .success ? value : nil
  }

  fileprivate var focusedDocumentWindow: AXUIElement? {
    guard let node = attr(kAXFocusedWindowAttribute), CFGetTypeID(node) == AXUIElementGetTypeID()
    else { return nil }
    return (node as! AXUIElement)
  }

  fileprivate var documentURL: URL? {
    let value = attr(kAXDocumentAttribute)
    if let url = value as? URL { return url }
    guard let path = value as? String else { return nil }
    return path.hasPrefix("/") ? URL(fileURLWithPath: path) : URL(string: path)
  }
}
