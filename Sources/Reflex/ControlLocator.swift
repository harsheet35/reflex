import ApplicationServices
import Foundation

enum ControlError: LocalizedError {
  case permission, noWindow, ambiguous, notFound, incomplete, changed
  var errorDescription: String? {
    switch self {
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

  private func matches(_ node: AXUIElement, _ label: String) -> Bool {
    guard let role = value(node, "AXRole") as? String,
      ["AXButton", "AXRadioButton", "AXCheckBox", "AXPopUpButton", "AXMenuButton"].contains(role)
    else { return false }
    return ["AXTitle", "AXDescription"].contains { key in
      guard let name = value(node, key) as? String else { return false }
      return name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(label)
        == .orderedSame
    }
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

  func locate(_ label: String) throws -> CGRect {
    target = nil
    let window = try focusedWindow()
    var stack = [window]
    let deadline = ContinuousClock.now + .seconds(3)
    var count = 0
    while let node = stack.popLast() {
      try Task.checkCancellation()
      count += 1
      guard count <= 600, ContinuousClock.now < deadline else { throw ControlError.incomplete }
      if matches(node, label), let bounds = frame(node), visible(node, at: bounds) {
        guard target == nil else {
          target = nil
          throw ControlError.ambiguous
        }
        target = (window, node, label, bounds)
      }
      var children: CFTypeRef?
      let result = AXUIElementCopyAttributeValue(node, "AXChildren" as CFString, &children)
      switch result {
      case .success: stack += children as? [AXUIElement] ?? []
      case .attributeUnsupported, .noValue: break
      default: throw ControlError.incomplete
      }
    }
    guard let target else { throw ControlError.notFound }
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
