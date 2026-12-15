import Foundation

struct Guide {
  let steps: [String]
  private(set) var index: Int
  var name: String { steps[index] }
  var progress: String { "\(index + 1) of \(steps.count)" }

  static func normalized(_ input: String) -> String {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
      .lowercased()
    let words = text.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation })
    return !words.isEmpty && words.allSatisfy({ $0 == "stop" }) ? "stop" : text
  }

  init?(available: [String], startingAt name: String, sequence: Bool = false) {
    let labels = sequence ? name.lowercased().components(separatedBy: " then ") : [name]
    guard labels.count <= 12 else { return nil }
    var selected: [String] = []
    for label in labels {
      let matches = available.filter { Self.normalized($0) == Self.normalized(label) }
      guard matches.count == 1 else { return nil }
      selected.append(matches[0])
    }
    steps = sequence ? selected : available
    guard let first = selected.first, let start = steps.firstIndex(of: first) else { return nil }
    index = start
  }

  mutating func move(_ input: String) -> Bool {
    var command = Self.normalized(input)
    switch command {
    case "next":
      guard index + 1 < steps.count else { return false }
      index += 1
    case "previous", "back":
      guard index > 0 else { return false }
      index -= 1
    case "repeat", "again": break
    default:
      for prefix in ["actually, ", "actually ", "show ", "highlight "]
      where command.hasPrefix(prefix) {
        command.removeFirst(prefix.count)
      }
      let matches = steps.indices.filter { Self.normalized(steps[$0]) == command }
      guard matches.count == 1 else { return false }
      index = matches[0]
    }
    return true
  }
}
