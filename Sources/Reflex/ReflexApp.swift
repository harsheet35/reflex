import ReflexCore
import SwiftUI
import WebKit

@main
struct ReflexApp: App {
  @NSApplicationDelegateAdaptor(QuickFind.self) private var quickFind
  var body: some Scene {
    Window("Reflex", id: "reflex") {
      Workspace(quickFind: quickFind)
        .onAppear { DispatchQueue.main.async { quickFind.launchBar() } }
    }
    .defaultSize(width: 960, height: 790)
  }
}

private struct BoardView: NSViewRepresentable {
  let web: WKWebView
  func makeNSView(context: Context) -> WKWebView { web }
  func updateNSView(_ nsView: WKWebView, context: Context) {}
}

private struct Workspace: View {
  @StateObject private var board = BoardController()
  @ObservedObject var quickFind: QuickFind
  @StateObject private var voice = Voice()
  @State private var settings = false
  @State private var welcome = !UserDefaults.standard.bool(forKey: "welcomeComplete")
  @State private var holding = false
  @State private var text = ""
  @FocusState private var focused: Bool

  private var busy: Bool { board.session.inFlight != nil }
  private var paused: Bool {
    board.session.pending == nil && !board.resolving && board.selected.isEmpty
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32)
          .accessibilityHidden(true)
        Text("Reflex").font(.system(size: 17, weight: .bold))
        Text("Sandbox").foregroundStyle(.secondary)
        Spacer()
        Button("Setup") { voice.cancel(); board.stop(); welcome = true }.disabled(busy)
        Button {
          quickFind.toggleWorkspaces()
        } label: {
          Label(
            quickFind.workspacesRegistered
              ? (quickFind.routines ? "Routines   ⌃⌥⌘R" : "Workspaces   ⌃⌥⌘W") : "Workspaces",
            systemImage: "square.grid.2x2")
        }.disabled(busy)
        Button {
          quickFind.toggleDesktop()
        } label: {
          Label(
            quickFind.commandRegistered ? "Commands   ⌃⌥⌘J" : "Commands", systemImage: "macwindow")
        }.disabled(busy)
        Button {
          quickFind.toggle()
        } label: {
          Label(
            quickFind.registered ? "Quick Find   ⌃⌥⌘F" : "Quick Find",
            systemImage: "magnifyingglass")
        }.disabled(busy)
      }.padding(.horizontal, 24).padding(.vertical, 10)
      sandbox
    }
    .frame(minWidth: 780, minHeight: 670)
    .disabled(welcome)
    .accessibilityHidden(welcome)
    .overlay {
      if welcome {
        Color.black.opacity(0.45).ignoresSafeArea()
        Welcome(shortcut: quickFind.commandRegistered ? "⌃⌥⌘J" : quickFind.desktopRegistered ? "⌃⌥⌘K" : "",
                ready: board.ready) { demo in
          UserDefaults.standard.set(true, forKey: "welcomeComplete")
          welcome = false
          if demo { board.preview("Move #42 to Review", local: true) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.32), radius: 30, y: 12)
      }
    }
  }

  private var sandbox: some View {
    BoardView(web: board.web)
      .allowsHitTesting(!voice.active && !busy)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            if let pending = board.session.pending {
              VStack(alignment: .leading, spacing: 6) {
                ForEach(pending, id: \.operation) { move in
                  HStack {
                    Text("#\(move.ticket.id)").monospacedDigit().foregroundStyle(.secondary)
                    Text(move.ticket.title).font(.headline)
                    Spacer()
                    Text("\(move.ticket.lane.rawValue) → \(move.destination.rawValue)")
                      .foregroundStyle(.mint)
                    Text("v\(move.ticket.version)").font(.caption).foregroundStyle(.secondary)
                    if pending.count > 1 && board.target != nil {
                      Button {
                        submit("Skip \(move.ticket.id)")
                      } label: {
                        Image(systemName: "xmark.circle")
                      }.buttonStyle(.plain).help("Remove #\(move.ticket.id) from this move")
                        .accessibilityLabel("Skip ticket \(move.ticket.id)")
                    }
                  }
                }
              }
              ApprovalButton(
                title: pending == board.session.undo
                  ? "Confirm undo"
                  : (pending.count == 1 ? "Confirm move" : "Move \(pending.count) tickets"),
                handler: board, proposal: pending)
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
              board.target == nil ? "Move 42 and 16 to Review" : "Try “Actually, Done”",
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
            if board.target != nil || !board.selected.isEmpty {
              Text(board.selected.isEmpty ? "Change to" : "Preview in").font(.callout)
              ForEach(
                Lane.allCases.filter {
                  $0 != board.session.pending?.first?.destination
                    && !(board.session.pending?.map(\.ticket.lane).contains($0) ?? false)
                }, id: \.self
              ) { lane in
                Button(lane.rawValue) {
                  text = ""
                  board.choose(lane)
                }.controlSize(.large).font(.body.weight(.medium))
                .disabled(voice.active || board.resolving)
              }
            } else if let undo = board.session.undo {
              Button("Preview undo · " + undo.map(\.ticket.id).labels) {
                text = ""
                board.previewUndo()
              }.disabled(!paused || voice.active)
            } else {
              Button("Move 42 and 16 to Review") { submit("Move 42 and 16 to Review") }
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
      .onChange(of: quickFind.sandboxDraft) {
        guard let draft = quickFind.sandboxDraft else { return }
        quickFind.sandboxDraft = nil
        guard !busy else { return }
        voice.cancel()
        board.stop()
        text = draft
        focused = true
      }
      .onReceive(
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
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
