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
            if let pending = board.session.pending {
              VStack(alignment: .leading, spacing: 3) {
                Text("#\(pending.ticket.id) · \(pending.ticket.title)").font(.headline)
                Text(
                  "\(pending.ticket.lane.rawValue) → \(pending.destination.rawValue) · v\(pending.ticket.version)"
                )
                .foregroundStyle(.mint).font(.body.weight(.medium))
              }
              Spacer()
              ApprovalButton(title: "Confirm move", handler: board, proposal: pending)
            } else {
              Text(board.status).font(.headline).textSelection(.enabled)
              Spacer()
            }
            Button("Stop") {
              voice.cancel()
              board.stop()
            }.disabled(paused && board.target == nil && !voice.active).keyboardShortcut(
              .cancelAction)
          }
          HStack {
            if #available(macOS 26, *) {
              Label(
                holding ? "Release to finish" : (voice.active ? "Listening…" : "Hold to talk"),
                systemImage: "mic.fill"
              )
              .padding(8).background(holding ? Color.red : Color.mint.opacity(0.2), in: Capsule())
              .contentShape(Rectangle())
              .focusable()
              .onKeyPress(.space, phases: .down) { _ in
                toggleVoice()
                return .handled
              }
              .help("With microphone focused, press Space to start or finish dictation.")
              .accessibilityAddTraits(.isButton)
              .accessibilityHint("Press to start dictation. Press again to finish.")
              .accessibilityAction { toggleVoice() }
              .gesture(
                DragGesture(minimumDistance: 0).onChanged { _ in
                  guard !holding, !voice.active else { return }
                  holding = true
                  toggleVoice()
                }.onEnded { _ in
                  holding = false
                  voice.release()
                })
            }
            TextField(
              board.target == nil ? "Type a command" : "Type a correction",
              text: Binding(
                get: { text },
                set: {
                  guard text != $0 else { return }
                  if !paused { board.stop(clearTarget: false) }
                  text = $0
                })
            )
            .textFieldStyle(.plain).font(.title3).focused($focused)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
              RoundedRectangle(cornerRadius: 8).stroke(focused ? Color.mint : .white.opacity(0.22))
            )
            .onSubmit { submit(text) }.disabled(voice.active)
            Button("Preview") { submit(text) }.disabled(text.isEmpty || voice.active)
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
            if let target = board.target {
              if board.session.pending?.destination.rawValue != "Done" {
                Button("Actually, Done") { submit("Actually, Done") }
                  .help("Change the destination of #\(target) to Done")
                  .disabled(voice.active || board.resolving)
              }
            } else if let undo = board.session.undo {
              Button("Preview undo · #\(undo.ticket.id) to \(undo.destination.rawValue)") {
                text = ""
                board.previewUndo()
              }.disabled(!paused || voice.active)
            } else {
              Button("Move #42 to Review") { submit("Move #42 to Review") }
                .disabled(voice.active || board.resolving)
            }
            Spacer()
            Text(board.timing)
            Text(
              board.route.isEmpty ? (board.provider.hosted ? "Hosted" : "On device") : board.route
            )
            .lineLimit(1).minimumScaleFactor(0.8)
          }.font(.caption.monospaced()).foregroundStyle(.white.opacity(0.84))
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
        if !paused || board.target != nil { board.stop() }
      }
      .onDisappear { voice.cancel() }
  }

  @available(macOS 26, *)
  private func toggleVoice() {
    if voice.active {
      voice.release()
      return
    }
    text = ""
    board.stop(clearTarget: false)
    voice.begin { submit($0) }
  }

  private func submit(_ command: String) {
    text = ""
    board.preview(command)
    focused = true
  }
}
