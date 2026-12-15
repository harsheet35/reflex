import Foundation

struct FileQuery: Codable, Equatable, Sendable {
  let name: String
  let parent: String?
  let literal: Bool

  static func parse(_ text: String, previous: Self?) -> Self? {
    let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty, !raw.contains("/") else { return nil }
    let command = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
    if let fix = command.wholeMatch(of: /(?i)actually,?\s+(?:in\s+)?(.+)/) {
      guard let previous else { return nil }
      return Self(name: previous.name, parent: String(fix.1), literal: false)
    }
    guard
      let request = command.wholeMatch(
        of: /(?i)(?:find|show|reveal)(?: me)?\s+(.+?)(?:\s+in\s+(.+))?/)
    else {
      return Self(name: raw, parent: nil, literal: true)
    }
    let name = String(request.1).replacing(/(?i)\s+dot\s+/, with: ".")
    return Self(name: name, parent: request.2.map(String.init), literal: false)
  }

  func matches(_ url: URL) -> Bool {
    if literal { return url.lastPathComponent == name }
    if let parent,
      url.deletingLastPathComponent().lastPathComponent.caseInsensitiveCompare(parent)
        != .orderedSame
    {
      return false
    }
    return url.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
      || (!name.contains(".")
        && url.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(name)
          == .orderedSame)
  }
}
