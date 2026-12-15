import ReflexCore
import SwiftUI
import WebKit

@MainActor
final class BoardController: NSObject, ObservableObject, WKNavigationDelegate {
  private struct Snapshot: Decodable {
    let board: String
    let ticket: Ticket?
  }

  private final class BoardObserver: NSObject, WKScriptMessageHandler {
    weak var controller: BoardController?

    func userContentController(
      _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) {
      guard message.frameInfo.isMainFrame, let controller, message.webView === controller.web,
        let text = message.body as? String,
        let state = try? JSONDecoder().decode(Snapshot.self, from: Data(text.utf8)),
        let ticket = state.ticket
      else { return }
      if message.name == "selectTicket" {
        controller.toggle(ticket.id)
        return
      }
      let proposal = controller.session.pending
      controller.session.observeEdit(board: state.board, ticket: ticket)
      if let changed = proposal?.first(where: { $0.ticket.id == ticket.id }),
        controller.session.pending == nil
      {
        controller.target = nil
        controller.timing = ""
        controller.route = ""
        controller.status =
          "Blocked. #\(ticket.id) changed from v\(changed.ticket.version) to v\(ticket.version). Preview again."
      }
    }
  }

  let web = WKWebView()
  @Published private(set) var session = Session()
  @Published private(set) var status = "Loading board…"
  @Published private(set) var ready = false
  @Published private(set) var timing = ""
  @Published private(set) var resolving = false
  @Published var provider: Provider = .rules {
    willSet { stop() }
  }
  @Published var model = "abliterant/qwen3.5-rana:9b" {
    willSet { stop() }
  }
  @Published private(set) var attempts = [String]()
  @Published private(set) var route = ""
  private var decision: Task<Void, Never>?
  @Published private(set) var target: TicketCommand?
  @Published private(set) var selected = [Int]()
  private let file =
    (Bundle.main.url(forResource: "Reflex_Reflex", withExtension: "bundle")
    .flatMap(Bundle.init(url:)) ?? Bundle.module).url(
      forResource: "index", withExtension: "html", subdirectory: "Board")!

  override init() {
    super.init()
    let observer = BoardObserver()
    observer.controller = self
    web.configuration.userContentController.add(observer, name: "externalEdit")
    web.configuration.userContentController.add(observer, name: "selectTicket")
    web.navigationDelegate = self
    web.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(
      action.targetFrame?.isMainFrame == true && action.request.url == file ? .allow : .cancel)
  }

  func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
    route = ""
    decision?.cancel()
    selected = []
    session = Session()
    target = nil
    ready = false
    resolving = false
    timing = ""
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    ready = true
    status = "Select up to three tickets, type a command or hold to talk."
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    route = ""
    decision?.cancel()
    selected = []
    session = Session()
    target = nil
    ready = false
    resolving = false
    status = "Board unavailable. Reopen Reflex to start a new session."
  }

  private func toggle(_ id: Int) {
    guard ready, session.inFlight == nil, !resolving, session.pending == nil else { return }
    target = nil
    if let index = selected.firstIndex(of: id) {
      selected.remove(at: index)
    } else if selected.count < 3 {
      selected.append(id)
    } else {
      status = "Three tickets selected. Deselect one to add another."
      return
    }
    timing = ""
    route = ""
    status =
      selected.isEmpty
      ? "Select up to three tickets, type a command or hold to talk."
      : "Selected \(selected.labels). Choose a destination to preview."
    web.callAsyncJavaScript(
      "window.board.select(ids)", arguments: ["ids": selected], in: nil, in: .page,
      completionHandler: nil)
  }

  func choose(_ lane: Lane) {
    let ids = selected.isEmpty ? target?.ids ?? [] : selected
    guard !ids.isEmpty else { return }
    preview("Move " + ids.labels + " to " + lane.rawValue, local: true)
  }

  private func highlight(_ moves: [Move]?) {
    let items: [[String: Any]] = (moves ?? []).map {
      ["id": $0.ticket.id, "to": $0.destination.rawValue]
    }
    web.callAsyncJavaScript(
      "window.board.preview(items)", arguments: ["items": items],
      in: nil, in: .page, completionHandler: nil)
  }

  func stop(clearTarget: Bool = true) {
    guard session.inFlight == nil else { return }
    route = ""
    decision?.cancel()
    let wasActive = !selected.isEmpty || resolving || session.pending != nil || target != nil
    selected = []
    session.invalidate()
    resolving = false
    if clearTarget { target = nil }
    highlight(nil)
    if let target {
      status = "Correcting \(target.label). Choose another lane or press Esc to clear."
    } else if wasActive {
      status = "Stopped. No move was sent."
    }
    timing = ""
  }

  func preview(_ command: String, local: Bool = false) {
    guard ready, session.inFlight == nil else { return }
    stop(clearTarget: false)
    let text = command.trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
    let start = Date()
    let revision = session.revision
    resolving = true
    let exact = TicketCommand.parse(text, previous: target)
    let previous = target?.ids.count == 1 ? target?.ids.first : nil
    let batch = text.matches(of: /[0-9]+/).count > 1 || (target?.ids.count ?? 0) > 1
    if local || provider == .rules || batch || text.lowercased().hasPrefix("skip")
      || (provider == .ollama && (exact != nil || Decision.ticket(text, previous: previous) == nil))
    {
      route = "Local rules · 0 calls"
      resolve(exact, start: start, revision: revision)
      return
    }
    route = "Request in progress"
    status = "Waiting for \(provider.rawValue)…"
    decision = Task { [provider, model] in
      do {
        try Task.checkCancellation()
        let result = try await Decision.run(provider, text: text, previous: previous, model: model)
        let stale = Task.isCancelled || revision != session.revision
        record(provider, start, stale ? "Canceled · " + result.usage : result.usage)
        guard !stale else { return }
        route = result.usage + " · cost unknown"
        resolve(
          result.intent.map { TicketCommand(ids: [$0.id], destination: $0.destination) },
          start: start, revision: revision)
      } catch {
        let stale = Task.isCancelled || revision != session.revision
        record(provider, start, stale ? "Canceled · usage unknown" : "Failed · usage unknown")
        guard !stale else { return }
        resolving = false
        self.target = nil
        route = "Usage unknown"
        status = "No preview. " + error.localizedDescription
      }
    }
  }

  private func record(_ provider: Provider, _ start: Date, _ usage: String) {
    let elapsed = Self.elapsed(start, provider.rawValue)
    attempts.insert("\(elapsed) · \(usage) · 0 retries · cost unknown", at: 0)
    attempts = Array(attempts.prefix(20))
  }

  private func resolve(_ intent: TicketCommand?, start: Date, revision: UUID) {
    guard let intent else {
      resolving = false
      target = nil
      status = "Name up to three tickets and one lane. Try “Move 42 and 16 to Review”."
      return
    }
    target = intent
    status = "Checking \(intent.label)…"
    web.callAsyncJavaScript(
      "return JSON.stringify(await Promise.all(ids.map(id => window.board.read(id))))",
      arguments: ["ids": intent.ids],
      in: nil, in: .page
    ) { [weak self] result in
      guard let self, self.session.revision == revision else { return }
      self.resolving = false
      guard let string = try? result.get() as? String,
        let snapshots = try? JSONDecoder().decode([Snapshot].self, from: Data(string.utf8)),
        snapshots.count == intent.ids.count, snapshots.compactMap({ $0.ticket?.id }) == intent.ids
      else {
        self.target = nil
        self.status = "Some tickets could not be found. Check the numbers and try again."
        return
      }
      let moves = snapshots.compactMap { state in
        state.ticket.map { Move(board: state.board, ticket: $0, destination: intent.destination) }
      }
      self.timing = Self.elapsed(start, "preview")
      self.present(moves)
    }
  }

  private func present(_ moves: [Move]) {
    guard session.propose(moves, for: session.revision) else {
      if let same = moves.first(where: { $0.ticket.lane == $0.destination }) {
        status =
          "#\(same.ticket.id) is already in \(same.destination.rawValue). Choose another lane or omit that ticket."
      } else {
        status = "No changes made. Preview the tickets again."
      }
      return
    }
    highlight(moves)
    status = "Review the proposed changes."
  }

  func previewUndo() {
    guard let undo = session.undo, session.inFlight == nil else { return }
    stop()
    present(undo)
  }

  func confirm(_ move: [Move]) {
    guard let data = try? JSONEncoder().encode(move),
      let payload = try? JSONSerialization.jsonObject(with: data),
      session.dispatch(move)
    else { return }
    target = nil
    status = "Checking the result…"
    let start = Date()
    // Once sent, read the receipt even if the acknowledgement is lost.
    web.callAsyncJavaScript(
      "return window.board.commitAll(move)", arguments: ["move": payload],
      in: nil, in: .page
    ) { [weak self] acknowledgment in
      guard let self, self.session.inFlight == move else { return }
      let rejected = (try? acknowledgment.get() as? Bool) == false
      self.web.callAsyncJavaScript(
        "return JSON.stringify(move.map(item => window.board.verify(item)))",
        arguments: ["move": payload], in: nil, in: .page
      ) { [weak self] result in
        guard let self, self.session.inFlight == move else { return }
        let tickets = (try? result.get() as? String).flatMap {
          try? JSONDecoder().decode([Ticket?].self, from: Data($0.utf8))
        }
        let outcome = self.session.finish(move, observed: tickets ?? [])
        self.timing = Self.elapsed(start, "check")
        self.highlight(nil)
        switch outcome {
        case .verified:
          self.status =
            "Verified · "
            + move.map { "#\($0.ticket.id) in \($0.destination.rawValue)" }.joined(separator: ", ")
        case .partial(let ids):
          let missing = move.map(\.ticket.id).filter { !ids.contains($0) }
          self.status =
            "Verified \(ids.labels). Could not verify \(missing.labels). Check history before retrying."
        case .unknown:
          self.status =
            rejected
            ? "Blocked. The board changed. No tickets moved."
            : "Could not verify the changes. Check board history."
        }
      }
    }
  }

  private static func elapsed(_ start: Date, _ stage: String) -> String {
    "\(stage) \(Int(-start.timeIntervalSinceNow * 1000)) ms"
  }
}

extension Array where Element == Int {
  var labels: String { map { "#\($0)" }.joined(separator: ", ") }
}

extension TicketCommand {
  var label: String { ids.labels }
}
