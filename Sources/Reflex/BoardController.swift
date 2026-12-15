import ReflexCore
import SwiftUI
import WebKit

@MainActor
final class BoardController: NSObject, ObservableObject, WKNavigationDelegate {
  private struct Snapshot: Decodable {
    let board: String
    let ticket: Ticket?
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
  private var decision: Task<Void, Never>?
  private var target: Int?
  private let file =
    (Bundle.main.url(forResource: "Reflex_Reflex", withExtension: "bundle")
    .flatMap(Bundle.init(url:)) ?? Bundle.module).url(
      forResource: "index", withExtension: "html", subdirectory: "Board")!

  override init() {
    super.init()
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
    decision?.cancel()
    session = Session()
    target = nil
    ready = false
    resolving = false
    timing = ""
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    ready = true
    status = "Try a move. You’ll review it before anything changes."
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    decision?.cancel()
    session = Session()
    target = nil
    ready = false
    resolving = false
    status = "Board unavailable. Reopen Reflex to start a new session."
  }

  private func highlight(_ move: Move?) {
    web.callAsyncJavaScript(
      "window.board.preview(id, lane)",
      arguments: ["id": move?.ticket.id ?? 0, "lane": move?.destination.rawValue ?? ""],
      in: nil, in: .page, completionHandler: nil)
  }

  func stop(clearTarget: Bool = true) {
    guard session.inFlight == nil else { return }
    decision?.cancel()
    session.invalidate()
    resolving = false
    if clearTarget { target = nil }
    highlight(nil)
    status = "Paused. No move was sent."
    timing = ""
  }

  func preview(_ command: String) {
    guard ready, session.inFlight == nil else { return }
    stop(clearTarget: false)
    let text = command.trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
    let start = Date()
    let revision = session.revision
    resolving = true
    if provider == .rules {
      resolve(Intent.parse(text, previous: target), start: start, revision: revision)
      return
    }
    status = "Waiting for \(provider.rawValue)…"
    decision = Task { [provider, target, model] in
      do {
        try Task.checkCancellation()
        let result = try await Decision.run(provider, text: text, previous: target, model: model)
        let stale = Task.isCancelled || revision != session.revision
        record(provider, start, stale ? "Canceled · " + result.usage : result.usage)
        guard !stale else { return }
        resolve(result.intent, start: start, revision: revision)
      } catch {
        let stale = Task.isCancelled || revision != session.revision
        record(provider, start, stale ? "Canceled · usage unknown" : "Failed · usage unknown")
        guard !stale else { return }
        resolving = false
        self.target = nil
        status = "No preview. " + error.localizedDescription
      }
    }
  }

  private func record(_ provider: Provider, _ start: Date, _ usage: String) {
    let elapsed = Self.elapsed(start, provider.rawValue)
    attempts.insert("\(elapsed) · \(usage) · 0 retries · cost unknown", at: 0)
    attempts = Array(attempts.prefix(20))
  }

  private func resolve(_ intent: Intent?, start: Date, revision: UUID) {
    guard let intent else {
      resolving = false
      target = nil
      status = "Specify one ticket and lane. Try “Move #42 to Review”."
      return
    }
    target = intent.id
    status = "Checking #\(intent.id)…"
    web.callAsyncJavaScript(
      "return JSON.stringify(window.board.read(id))", arguments: ["id": intent.id],
      in: nil, in: .page
    ) { [weak self] result in
      guard let self, self.session.revision == revision else { return }
      self.resolving = false
      guard let string = try? result.get() as? String,
        let snapshot = try? JSONDecoder().decode(Snapshot.self, from: Data(string.utf8)),
        let ticket = snapshot.ticket, ticket.id == intent.id
      else {
        self.target = nil
        self.status = "Couldn’t resolve #\(intent.id). Check the board."
        return
      }
      self.timing = Self.elapsed(start, "preview")
      self.present(Move(board: snapshot.board, ticket: ticket, destination: intent.destination))
    }
  }

  private func present(_ move: Move) {
    guard session.propose(move, for: session.revision) else {
      status = "Already in \(move.destination.rawValue)."
      return
    }
    highlight(move)
    status =
      "#\(move.ticket.id)  \(move.ticket.title)     \(move.ticket.lane.rawValue) → \(move.destination.rawValue)"
  }

  func previewUndo() {
    guard let undo = session.undo, session.inFlight == nil else { return }
    stop()
    present(undo)
  }

  func confirm(_ move: Move) {
    guard let data = try? JSONEncoder().encode(move),
      let payload = try? JSONSerialization.jsonObject(with: data),
      session.dispatch(move)
    else { return }
    target = nil
    status = "Checking the result…"
    let start = Date()
    // Once sent, read the receipt even if the acknowledgement is lost.
    web.callAsyncJavaScript(
      "return window.board.commit(move)", arguments: ["move": payload],
      in: nil, in: .page
    ) { [weak self] _ in
      guard let self, self.session.inFlight == move else { return }
      self.web.callAsyncJavaScript(
        "return JSON.stringify(window.board.verify(move))",
        arguments: ["move": payload], in: nil, in: .page
      ) { [weak self] result in
        guard let self, self.session.inFlight == move else { return }
        let ticket = (try? result.get() as? String).flatMap {
          try? JSONDecoder().decode(Ticket.self, from: Data($0.utf8))
        }
        let verified = self.session.finish(move, observed: ticket)
        self.timing = Self.elapsed(start, "check")
        self.highlight(nil)
        self.status =
          verified
          ? "Verified  ·  #\(move.ticket.id) moved to \(move.destination.rawValue)."
          : "Couldn’t verify the move. Check board history before trying again."
      }
    }
  }

  private static func elapsed(_ start: Date, _ stage: String) -> String {
    "\(stage) \(Int(-start.timeIntervalSinceNow * 1000)) ms"
  }
}
