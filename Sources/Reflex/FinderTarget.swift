import Foundation

struct FinderTarget: Hashable, Sendable {
  let url: URL
  private let device: UInt64
  private let inode: UInt64
  private let created: Date
  private let modified: Date
  private let size: UInt64

  init(_ file: URL) throws {
    let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
    guard attributes[.type] as? FileAttributeType == .typeRegular,
      let device = attributes[.systemNumber] as? NSNumber,
      let inode = attributes[.systemFileNumber] as? NSNumber,
      let created = attributes[.creationDate] as? Date,
      let modified = attributes[.modificationDate] as? Date,
      let size = attributes[.size] as? NSNumber,
      Self.canonical(file) == file.path
    else { throw CocoaError(.fileReadUnknown) }
    self.url = file
    self.device = device.uint64Value
    self.inode = inode.uint64Value
    self.created = created
    self.modified = modified
    self.size = size.uint64Value
  }

  static func canonical(_ url: URL) -> String? {
    guard let path = realpath(url.path, nil) else { return nil }
    defer { free(path) }
    return String(cString: path)
  }

  static func search(in root: URL, name: String) async throws -> [Self] {
    try await search(in: root, query: FileQuery(name: name, parent: nil, literal: true))
  }

  static func search(in root: URL, query: FileQuery, modified: DateInterval? = nil) async throws
    -> [Self]
  {
    guard !query.name.isEmpty, !query.name.contains("/"), let path = canonical(root)
    else { throw CocoaError(.fileReadInvalidFileName) }
    var failed = false
    guard
      let files = FileManager.default.enumerator(
        at: URL(fileURLWithPath: path),
        includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey],
        options: [.skipsHiddenFiles, .skipsPackageDescendants],
        errorHandler: { _, _ in
          failed = true
          return false
        }
      )
    else { throw CocoaError(.fileReadUnknown) }
    var found = [Self]()
    for (index, item) in files.enumerated() {
      try Task.checkCancellation()
      guard index < 10000 else { throw CocoaError(.fileReadTooLarge) }
      guard let url = item as? URL, query.matches(url) else { continue }
      let info = try url.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey,
      ])
      if info.isRegularFile == true && info.isSymbolicLink != true && info.isAliasFile != true {
        if let modified {
          guard
            let date = try url.resourceValues(forKeys: [.contentModificationDateKey])
              .contentModificationDate
          else { throw CocoaError(.fileReadUnknown) }
          guard date >= modified.start && date < modified.end else { continue }
        }
        found.append(try Self(url))
      }
    }
    guard !failed else { throw CocoaError(.fileReadUnknown) }
    return found.sorted { $0.url.path < $1.url.path }
  }
}
