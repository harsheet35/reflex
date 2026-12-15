import SwiftUI
import WebKit

@main
struct ReflexApp: App {
  var body: some Scene {
    Window("Reflex", id: "reflex") {
      Workspace()
    }
    .defaultSize(width: 910, height: 760)
  }
}

private struct BoardView: NSViewRepresentable {
  let web: WKWebView
  func makeNSView(context: Context) -> WKWebView { web }
  func updateNSView(_ nsView: WKWebView, context: Context) {}
}

private struct Workspace: View {
  @StateObject private var board = BoardController()
  @StateObject private var finder = FinderController()
  @StateObject private var voice = Voice()
  @State private var settings = false
  @State private var holding = false
  @State private var showFinder = false
  @State private var text = ""
  @FocusState private var focused: Bool

  private var busy: Bool { board.session.inFlight != nil }
  private var paused: Bool { board.session.pending == nil && !board.resolving }

  var body: some View {
    VStack(spacing: 0) {
      Picker("Workspace", selection: $showFinder) {
        Text("Sandbox").tag(false)
        Text("Finder").tag(true)
      }
      .pickerStyle(.segmented).labelsHidden().frame(width: 240).padding(10)
      .disabled(busy || finder.dispatched)
      .onChange(of: showFinder) {
        voice.cancel()
        board.stop()
      }
      if showFinder { FinderView(finder: finder) } else { sandbox }
    }
    .frame(minWidth: 780, minHeight: 670)
  }

  private var sandbox: some View {
    BoardView(web: board.web)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Text(board.status).font(.headline).textSelection(.enabled)
            Spacer()
            if let pending = board.session.pending {
              ApprovalButton(title: "Confirm move", handler: board, proposal: pending)
            }
            Button("Stop") {
              voice.cancel()
              board.stop()
            }.disabled(paused && !voice.active).keyboardShortcut(.cancelAction)
          }
          HStack {
            if #available(macOS 26, *) {
              Label(holding ? "Release to finish" : "Hold to talk", systemImage: "mic.fill")
                .padding(8).background(holding ? Color.red : Color.mint.opacity(0.2), in: Capsule())
                .contentShape(Rectangle())
                .gesture(
                  DragGesture(minimumDistance: 0).onChanged { _ in
                    guard !holding, !voice.active else { return }
                    holding = true
                    text = ""
                    board.stop(clearTarget: false)
                    voice.begin { submit($0) }
                  }.onEnded { _ in
                    holding = false
                    voice.release()
                  })
            }
            TextField(
              "Move #42 to Review",
              text: Binding(
                get: { text },
                set: {
                  if !paused { board.stop(clearTarget: false) }
                  text = $0
                })
            )
            .textFieldStyle(.plain).font(.title3).focused($focused)
            .onSubmit { submit(text) }.disabled(voice.active)
            Button("Preview") { submit(text) }.disabled(text.isEmpty || voice.active)
            Button("Preview undo") {
              text = ""
              board.previewUndo()
            }.disabled(board.session.undo == nil || !paused || voice.active)
          }
          if !voice.feedback.isEmpty { Text(voice.feedback).foregroundStyle(.mint).lineLimit(2) }
          HStack {
            Button {
              settings.toggle()
            } label: {
              Label(board.provider.rawValue, systemImage: "slider.horizontal.3")
            }.disabled(voice.active).popover(isPresented: $settings) {
              ProviderSettings(board: board)
            }
            Text(board.timing)
            Spacer()
            Text(
              board.provider == .rules
                ? "0 API calls"
                : (board.resolving
                  ? "Cost unknown"
                  : board.attempts.first(where: { $0.hasPrefix(board.provider.rawValue) })
                    ?? "Cost unknown")
            )
            .lineLimit(1).minimumScaleFactor(0.8)
          }.font(.caption.monospaced()).foregroundStyle(.secondary)
          HStack {
            Button("Move #42 to Review") { submit("Move #42 to Review") }
            Button("Actually, Done") { submit("Actually, Done") }
          }.disabled(voice.active).buttonStyle(.link)
        }
        .padding(16).disabled(!board.ready || busy)
        .background(
          Color(red: 0.075, green: 0.12, blue: 0.12), in: RoundedRectangle(cornerRadius: 18)
        )
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3).padding(14)
        .environment(\.colorScheme, .dark)
      }
      .onAppear { focused = true }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)
      ) { _ in
        holding = false
        voice.cancel()
        if !paused { board.stop() }
      }
      .onDisappear { voice.cancel() }
  }

  private func submit(_ command: String) {
    text = ""
    board.preview(command)
    focused = true
  }
}
