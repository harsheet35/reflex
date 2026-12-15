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
        if !paused { board.stop() }
      }
      if showFinder { FinderView(finder: finder) } else { sandbox }
    }
    .frame(minWidth: 780, minHeight: 670)
  }

  private var sandbox: some View {
    VStack(spacing: 0) {
      BoardView(web: board.web)
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Image(systemName: "waveform.path").foregroundStyle(.mint)
          Text("Reflex").font(.headline)
          Text("Sandbox").foregroundStyle(.secondary)
          Spacer()
          Text(board.timing)
          Text("Local rules  ·  0 API calls").foregroundStyle(.secondary)
        }.font(.system(.caption, design: .monospaced))
        Text(board.status).font(.system(size: 17, weight: .medium)).textSelection(.enabled)
        HStack {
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
          .onSubmit { submit(text) }
          if let pending = board.session.pending {
            ApprovalButton(title: "Confirm move", handler: board, proposal: pending)
          } else {
            Button("Preview") { submit(text) }.disabled(text.isEmpty)
          }
          Button("Stop") { board.stop() }.disabled(paused).keyboardShortcut(.cancelAction)
        }.padding(12).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
        HStack {
          Button("Move #42 to Review") { submit("Move #42 to Review") }
          Button("Actually, Done") { submit("Actually, Done") }
          Spacer()
          Button("Preview undo") {
            text = ""
            board.previewUndo()
          }
          .disabled(board.session.undo == nil || !paused)
        }
      }
      .padding(24).disabled(!board.ready || busy)
      .background(Color(red: 0.075, green: 0.12, blue: 0.12))
      .environment(\.colorScheme, .dark)
    }
    .onAppear { focused = true }
  }

  private func submit(_ command: String) {
    text = ""
    board.preview(command)
    focused = true
  }
}
