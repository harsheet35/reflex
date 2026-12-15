import AppKit

@MainActor
protocol ApprovalHandler: AnyObject {
  associatedtype Proposal
  func confirm(_ proposal: Proposal)
}

extension BoardController: ApprovalHandler {}

@MainActor
final class FinderController: ObservableObject, ApprovalHandler {
  var onDocumentResult: ((String) -> Void)?
  @Published var draft: String?
  @Published private(set) var matches = [FinderTarget]()
  @Published private(set) var status = "Choose a folder and enter an exact filename."
  @Published private(set) var checking = false
  @Published private(set) var dispatched = false
  private var search: Task<Void, Never>?
  private var root: URL?
  @Published private(set) var query: FileQuery?
  private let authorized: () -> Bool
  private let focus: () -> Int?

  init(
    authorized: @escaping () -> Bool = { AXIsProcessTrusted() },
    focus: @escaping () -> Int? = {
      NSApplication.shared.isActive ? NSApplication.shared.keyWindow?.windowNumber : nil
    }
  ) {
    self.focus = focus
    self.authorized = authorized
  }

  func stop(_ message: String = "Stopped. Preview again to continue.") {
    guard !dispatched else { return }
    search?.cancel()
    matches = []
    checking = false
    status = message
  }

  func reset() {
    guard !dispatched else { return }
    query = nil
    stop("Ready for a new search.")
  }

  @discardableResult
  func preview(in folder: URL, name: String) -> Task<Void, Never> {
    guard !dispatched else { return Task {} }
    stop("Looking for matches…")
    if root != folder { query = nil }
    root = folder
    guard let request = FileQuery.parse(name, previous: query) else {
      stop("Enter a filename or try “Find report in May”.")
      return Task {}
    }
    query = request
    checking = true
    let task = Task {
      do {
        let files = try await FinderTarget.search(in: folder, query: request)
        guard !Task.isCancelled else { return }
        checking = false
        matches = files
        switch files.count {
        case 0: status = "No exact match."
        case 1: status = "Review the path before revealing this file."
        default: status = "Choose one of \(files.count) matching files."
        }
      } catch {
        if !Task.isCancelled { stop("Search incomplete. Choose a smaller, readable folder.") }
      }
    }
    search = task
    return task
  }

  func copyPath(_ proposal: FinderTarget, to pasteboard: NSPasteboard = .general) {
    guard !checking, !dispatched, matches.contains(proposal) else { return }
    guard (try? FinderTarget(proposal.url)) == proposal else {
      stop("File changed. Search again.")
      return
    }
    pasteboard.clearContents()
    status =
      pasteboard.setString(proposal.url.path, forType: .string)
      ? "Copied path for " + proposal.url.lastPathComponent : "Could not copy path."
  }

  func confirm(_ proposal: FinderTarget) {
    dispatch(proposal, document: nil)
  }

  func open(_ document: DocumentOpen) {
    dispatch(document.file, document: document)
  }

  private func dispatch(_ proposal: FinderTarget, document: DocumentOpen?) {
    guard !checking, !dispatched, let root, let query, matches.contains(proposal) else { return }
    guard authorized() else {
      stop("Accessibility access required. Allow access and preview again.")
      return
    }
    guard let window = focus() else {
      stop("Window lost focus.")
      return
    }
    checking = true
    status = "Checking file identity…"
    search = Task {
      let current = try? await FinderTarget.search(in: root, query: query)
      guard !Task.isCancelled else { return }
      guard current == matches, authorized(), focus() == window else {
        stop("Files, focus or permissions changed. Preview again.")
        return
      }
      matches = []
      checking = false
      dispatched = true
      defer { dispatched = false }
      if let document {
        status = "Opening in " + document.app + "…"
        status = await document.open()
        onDocumentResult?(status)
        return
      }
      status = "Sent to Finder. Checking selection…"
      NSWorkspace.shared.activateFileViewerSelecting([proposal.url])
      let verified = await FinderSelection.verify(proposal)
      status =
        verified
        ? "Verified selection · \(proposal.url.path)"
        : "Sent to Finder. Could not verify selection."
    }
  }
}
