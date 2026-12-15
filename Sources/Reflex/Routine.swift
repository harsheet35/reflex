import Foundation

struct Routine {
  let workspace: AppWorkspace
  let file: FileQuery?
  let day: DateInterval?

  init?(_ input: String, saved: [AppWorkspace], now: Date = Date(), calendar: Calendar = .current) {
    let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
      let command = raw.wholeMatch(
        of:
          /(?i)(?:start|launch)\s+(.+?)(?:\s+(?:and(?: then)?|then)\s+find(?: me)?\s+(.+?))?[.!?]?/)
    else { return nil }
    let name = String(command.1)
    let matches = saved.filter { item in
      [item.name, "my " + item.name, item.name + " workspace", "my " + item.name + " workspace"]
        .contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }
    guard matches.count == 1 else { return nil }
    workspace = matches[0]
    guard let text = command.2 else {
      file = nil
      day = nil
      return
    }
    var filename = String(text)
    if let relative = filename.wholeMatch(of: /(?i)(today|yesterday)['’]s\s+(.+)/) {
      let offset = relative.1.lowercased() == "today" ? 0 : -1
      guard let date = calendar.date(byAdding: .day, value: offset, to: now),
        let interval = calendar.dateInterval(of: .day, for: date)
      else { return nil }
      day = interval
      filename = String(relative.2)
    } else {
      day = nil
    }
    guard let request = FileQuery.parse("find " + filename, previous: nil), !request.literal else {
      return nil
    }
    file = request
  }
}

struct RoutineSearch {
  let folder: URL
  let resolvedPath: String
  let query: FileQuery
  let day: DateInterval?

  init?(folder: URL, query: FileQuery, day: DateInterval?) {
    guard let path = FinderTarget.canonical(folder),
      (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isDirectoryKey]).isDirectory)
        == true
    else { return nil }
    self.folder = folder
    resolvedPath = path
    self.query = query
    self.day = day
  }

  func matches() async throws -> [FinderTarget] {
    guard FinderTarget.canonical(folder) == resolvedPath else { throw CocoaError(.fileReadUnknown) }
    return try await FinderTarget.search(
      in: URL(fileURLWithPath: resolvedPath), query: query, modified: day)
  }
}
