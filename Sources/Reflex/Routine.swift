import Foundation

enum RelativeDay: String, Codable {
  case today, yesterday
}

struct Routine {
  let workspace: AppWorkspace
  let file: FileQuery?
  let day: RelativeDay?

  init?(_ input: String, saved: [AppWorkspace]) {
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
      day = relative.1.lowercased() == "today" ? .today : .yesterday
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

struct RoutineSearch: Codable, Equatable, Sendable {
  let folder: URL
  let query: FileQuery
  let day: RelativeDay?
  private let device: UInt64
  private let inode: UInt64
  private let created: Date

  var title: String {
    (day.map { $0.rawValue.capitalized + "’s " } ?? "") + query.name
      + (query.parent.map { " in " + $0 } ?? "")
  }

  init?(folder: URL, query: FileQuery, day: RelativeDay?) {
    guard let path = FinderTarget.canonical(folder),
      let attributes = try? FileManager.default.attributesOfItem(atPath: path),
      attributes[.type] as? FileAttributeType == .typeDirectory,
      let device = attributes[.systemNumber] as? NSNumber,
      let inode = attributes[.systemFileNumber] as? NSNumber,
      let created = attributes[.creationDate] as? Date
    else { return nil }
    self.folder = URL(fileURLWithPath: path, isDirectory: true)
    self.device = device.uint64Value
    self.inode = inode.uint64Value
    self.created = created
    self.query = query
    self.day = day
  }

  func matches(now: Date = Date(), calendar: Calendar = .current) async throws -> [FinderTarget] {
    guard Self(folder: folder, query: query, day: day) == self else {
      throw WorkspaceError.folderChanged
    }
    var interval: DateInterval?
    if let day {
      guard let date = calendar.date(byAdding: .day, value: day == .today ? 0 : -1, to: now),
        let bounds = calendar.dateInterval(of: .day, for: date)
      else { throw CocoaError(.fileReadUnknown) }
      interval = bounds
    }
    return try await FinderTarget.search(in: folder, query: query, modified: interval)
  }
}
