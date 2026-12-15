import AppKit
import FreefallClient
import FreefallCore

// A failed accessibility action must never fall through to synthesized keys or clicks.
final class AXOnlyPoster: EventPoster {
  func post(_ event: OSEvent, to target: PostTarget) throws { throw ControlError.changed }
}

actor TextInsertion {
  private struct Target {
    let field: AXNode
    let url: URL
    let before: String
    let snapshot: ElementSnapshot
  }

  private let pid: pid_t
  nonisolated let text: String
  private var pending: Target?

  init(pid: pid_t, text: String) {
    self.pid = pid
    self.text = text
  }

  static func valid(_ text: String) -> Bool {
    !text.isEmpty && text.count <= 120 && text.rangeOfCharacter(from: .controlCharacters) == nil
      && !text.contains(where: { $0.isNewline })
  }

  private func target() throws -> Target {
    let app = AXNode.application(pid: pid)
    var range = CFRange()
    guard app.attr(kAXFrontmostAttribute) as? Bool == true, let field = app.focused,
      field.pid == pid, field.role == kAXTextAreaRole, field.subrole != kAXSecureTextFieldSubrole,
      field.isSettable(kAXSelectedTextAttribute),
      let window = field.attr(kAXWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID(),
      let path = AXNode(window as! AXUIElement).string(kAXDocumentAttribute),
      let url = URL(string: path), url.isFileURL, url.pathExtension.lowercased() == "txt",
      let snapshot = ElementReader.snapshot(field), let before = field.value,
      let selection = field.attr(kAXSelectedTextRangeAttribute),
      CFGetTypeID(selection) == AXValueGetTypeID(),
      AXValueGetValue(selection as! AXValue, .cfRange, &range),
      range.length == 0, range.location == before.utf16.count
    else { throw ControlError.changed }
    return Target(field: field, url: url, before: before, snapshot: snapshot)
  }

  private func check(_ field: AXNode, against snapshot: ElementSnapshot) throws {
    let executor = FreefallClient.Executor(
      mode: .dryRun, targetApp: "com.apple.TextEdit", poster: AXOnlyPoster())
    guard executor.executeElement(
      .typeElement(n: 1, text: text), node: field, expected: snapshot, mapping: nil
    ).ok else { throw ControlError.changed }
  }

  func preview() throws -> URL {
    pending = nil
    guard Self.valid(text) else { throw ControlError.changed }
    let next = try target()
    try check(next.field, against: next.snapshot)
    pending = next
    return next.url
  }

  func insert() throws -> Bool {
    guard let expected = pending else { throw ControlError.changed }
    pending = nil
    try check(expected.field, against: expected.snapshot)
    let now = try target()
    guard CFEqual(now.field.element, expected.field.element), now.url == expected.url,
      now.before.utf16.elementsEqual(expected.before.utf16),
      ElementCheck.changed(expected.snapshot, now.snapshot) == nil
    else { throw ControlError.changed }
    try Task.checkCancellation()
    // Freefall's general typing path can rewrite AXValue on failure. Insert once instead.
    _ = now.field.set(kAXSelectedTextAttribute, text as CFString)
    return now.field.value?.utf16.elementsEqual((expected.before + text).utf16) == true
  }
}
