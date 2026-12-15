import ApplicationServices
import SwiftUI

struct ApprovalButton<Handler: ApprovalHandler>: View {
  let title: String
  let handler: Handler
  let proposal: Handler.Proposal

  var body: some View {
    Button(title) { handler.confirm(proposal) }
      .buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
  }
}

struct FinderView: View {
  @ObservedObject var finder: FinderController
  @State private var folder: URL?
  @State private var name = ""
  @State private var permissionNeeded = false

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Label("Reveal in Finder", systemImage: "folder").font(.title)
      Text("Search visible files in one folder and its subfolders. Reflex only selects the file.")
        .foregroundStyle(.secondary)
      HStack {
        Button("Choose folder…") {
          let panel = NSOpenPanel()
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          if panel.runModal() == .OK {
            folder = panel.url
            finder.stop("Enter a filename, including its extension.")
          }
        }
        Text(folder?.path ?? "No folder selected").lineLimit(2).truncationMode(.middle)
      }
      HStack {
        TextField(
          "report.txt",
          text: Binding(
            get: { name },
            set: {
              finder.stop("Preview to check the new name.")
              name = $0
            })
        ).textFieldStyle(.roundedBorder)
        Button("Preview") {
          if let folder { finder.preview(in: folder, name: name) }
        }.disabled(folder == nil || name.isEmpty || finder.checking)
        Button("Stop") { finder.stop() }.keyboardShortcut(.cancelAction)
          .disabled(!finder.checking && finder.matches.isEmpty)
      }
      Text(finder.status).font(.headline).textSelection(.enabled)
      if permissionNeeded {
        Button("Request Accessibility access for verification") {
          _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
      }
      ScrollView {
        LazyVStack {
          ForEach(finder.matches, id: \.self) { file in
            HStack {
              Text(file.url.path).font(.body.monospaced()).textSelection(.enabled)
              Spacer()
              ApprovalButton(title: "Reveal", handler: finder, proposal: file)
                .disabled(finder.checking || permissionNeeded)
            }.padding().background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
          }
        }
      }
    }
    .padding(32).disabled(finder.dispatched)
    .onAppear { permissionNeeded = !AXIsProcessTrusted() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      permissionNeeded = !AXIsProcessTrusted()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
      if finder.checking || !finder.matches.isEmpty { finder.stop("Focus changed. Preview again.") }
    }
    .onDisappear { finder.stop() }
  }
}
