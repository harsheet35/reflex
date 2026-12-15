import AppKit
import ApplicationServices

enum FinderSelection {
  private static func attribute(_ element: AXUIElement, _ key: String) -> AnyObject? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success
    else { return nil }
    return value
  }

  // Finder icon view exposes a selected group. Its image carries the file URL.
  static func selectedURLs(_ window: AXUIElement) -> [URL]? {
    var stack = [window]
    var result: [URL]?
    for _ in 0..<256 {
      guard let element = stack.popLast() else { return result }
      let role = attribute(element, "AXRole") as? String
      if role == "AXList" {
        let selected = attribute(element, "AXSelectedChildren") as? [AXUIElement] ?? []
        if selected.isEmpty { continue }
        guard selected.count <= 5, result == nil else { return nil }
        var files: [URL] = []
        for item in selected {
          let children = attribute(item, "AXChildren") as? [AXUIElement] ?? []
          let urls = ([item] + children).compactMap { node -> URL? in
            guard attribute(node, "AXSelected") as? Bool == true else { return nil }
            return attribute(node, "AXURL") as? URL
          }
          guard urls.count == 1 else { return nil }
          files.append(urls[0])
        }
        result = files
      } else if ["AXWindow", "AXSplitGroup", "AXScrollArea", "AXGroup"].contains(role) {
        stack += attribute(element, "AXChildren") as? [AXUIElement] ?? []
      }
    }
    return nil
  }

  static func verify(_ target: FinderTarget) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(3)
    var pinned: AXUIElement?
    var previousMatch = false
    while ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(100))
      guard !Task.isCancelled, AXIsProcessTrusted(),
        let app = NSWorkspace.shared.frontmostApplication
      else { return false }
      if app.processIdentifier == ProcessInfo.processInfo.processIdentifier && pinned == nil {
        continue
      }
      guard app.bundleIdentifier == "com.apple.finder" else { return false }
      let finder = AXUIElementCreateApplication(app.processIdentifier)
      guard let value = attribute(finder, "AXFocusedWindow") else {
        if pinned != nil { return false }
        continue
      }
      let window = value as! AXUIElement
      if let pinned, !CFEqual(pinned, window) { return false }
      pinned = window
      guard let urls = selectedURLs(window), urls.count == 1, let url = urls.first else {
        if previousMatch { return false }
        continue
      }
      guard url.isFileURL, FinderTarget.canonical(url) == target.url.path,
        (try? FinderTarget(target.url)) == target, app.isActive,
        let current = attribute(finder, "AXFocusedWindow"), CFEqual(current, window)
      else { return false }
      if previousMatch { return true }
      previousMatch = true
    }
    return false
  }
}
