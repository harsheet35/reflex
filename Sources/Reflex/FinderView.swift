import ApplicationServices
import SwiftUI

struct ApprovalButton<Handler: ApprovalHandler>: View {
  let title: String
  let handler: Handler
  let proposal: Handler.Proposal

  var body: some View {
    Button { handler.confirm(proposal) } label: {
      Text(title).fontWeight(.semibold).foregroundStyle(.black)
        .padding(.horizontal, 13).frame(minHeight: 30)
        .background(Color(red: 0.41, green: 0.95, blue: 0.81), in: Capsule())
    }.buttonStyle(.plain)
  }
}

struct FinderView: View {
  @ObservedObject var finder: FinderController
  let dismiss: () -> Void
  @StateObject private var voice = Voice()
  @State private var folder: URL?
  @State private var name = ""
  @State private var permissionNeeded = false
  @FocusState private var focused: Bool

  private func choose() {
    let picker = NSOpenPanel()
    picker.canChooseFiles = false
    picker.canChooseDirectories = true
    picker.prompt = "Use folder"
    picker.message = "Reflex searches names only in this folder and its subfolders."
    if picker.runModal() == .OK {
      folder = picker.url
      finder.reset()
      submit(name)
    }
    focused = true
  }

  private func acceptDraft() {
    guard let draft = finder.draft else { return }
    finder.draft = nil
    voice.cancel()
    finder.reset()
    name = draft
    submit(draft)
  }

  private func submit(_ command: String) {
    guard let folder, !command.isEmpty, !finder.dispatched else { return }
    finder.preview(in: folder, name: command)
  }

  private func stop() {
    voice.cancel()
    finder.reset()
    name = ""
    focused = true
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Button(action: choose) {
          Label(folder?.lastPathComponent ?? "Choose folder…", systemImage: "folder")
            .lineLimit(1)
        }.help(folder?.path ?? "Choose the folder to search")
        Text("On this Mac").font(.caption).foregroundStyle(.secondary)
        Spacer()
        Button("Close") {
          stop()
          dismiss()
        }.keyboardShortcut(.cancelAction)
      }
      HStack(spacing: 12) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField(
          "Find report in May",
          text: Binding(
            get: { name },
            set: {
              guard name != $0 else { return }
              finder.stop("Press Return to search.")
              name = $0
            })
        )
        .textFieldStyle(.plain).font(.title3).focused($focused)
        .onSubmit { submit(name) }
        .disabled(voice.active || folder == nil)
        if #available(macOS 26, *) {
          Button {
            if voice.active {
              voice.release()
            } else {
              finder.stop("Listening…")
              voice.begin { command in
                name = command
                submit(command)
              }
            }
          } label: {
            Image(systemName: voice.active ? "stop.fill" : "mic.fill")
          }.disabled(folder == nil).accessibilityLabel(
            voice.active ? "Finish dictation" : "Dictate a file search")
        }
        if finder.checking || voice.active {
          Button("Stop", action: stop)
        } else {
          Button("Search") { submit(name) }.disabled(name.isEmpty || folder == nil)
            .buttonStyle(.borderedProminent)
        }
      }
      .padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
      if folder == nil {
        ContentUnavailableView(
          "Choose where to search", systemImage: "folder.badge.magnifyingglass",
          description: Text(
            "Pick a folder once per session. Type or dictate a filename, then review the path before revealing it in Finder."
          ))
      } else {
        Text(
          !voice.feedback.isEmpty && (voice.active || finder.status == "Listening…")
            ? voice.feedback : finder.status
        )
        .font(.headline).textSelection(.enabled)
        if permissionNeeded && !finder.matches.isEmpty {
          HStack {
            Text("Allow Accessibility to verify Finder’s selection.").font(.callout)
            Spacer()
            Button("Request access") {
              _ = AXIsProcessTrustedWithOptions(
                ["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            }
          }
        }
        if finder.matches.isEmpty && !finder.checking && !finder.dispatched {
          Text(
            "Try “Find report” or “Find report in May”. For an exact match, type the full filename."
          )
          .foregroundStyle(.secondary)
        }
        ScrollView {
          LazyVStack(spacing: 8) {
            ForEach(finder.matches, id: \.self) { file in
              HStack {
                Image(systemName: "doc.text").font(.title2).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 3) {
                  Text(file.url.lastPathComponent).font(.headline)
                  Text(file.url.deletingLastPathComponent().path).font(.caption.monospaced())
                    .textSelection(.enabled).foregroundStyle(.secondary)
                }
                Spacer()
                if let document = DocumentOpen(file) {
                  Button("Open in " + document.app) { finder.open(document) }
                    .disabled(finder.checking || permissionNeeded)
                    .accessibilityLabel("Open " + file.url.path + " in " + document.app)
                }
                Button {
                  finder.copyPath(file)
                } label: {
                  Image(systemName: "doc.on.doc")
                }
                .help("Copy path")
                .disabled(finder.checking)
                .accessibilityLabel("Copy path for " + file.url.path)
                ApprovalButton(title: "Reveal", handler: finder, proposal: file)
                  .disabled(finder.checking || permissionNeeded)
                  .accessibilityLabel("Reveal " + file.url.path)
              }.padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
            }
          }
        }
        if let query = finder.query, !finder.matches.isEmpty {
          Text("Searching for “\(query.name)”. To narrow the results, try “Actually, April”.")
            .font(.caption).foregroundStyle(.secondary)
        }
      }
    }
    .padding(20).frame(minWidth: 520, minHeight: 420)
    .disabled(finder.dispatched)
    .onChange(of: finder.draft) { acceptDraft() }
    .onAppear {
      acceptDraft()
      permissionNeeded = !AXIsProcessTrusted()
      focused = true
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
      note in
      guard note.object is NSPanel else { return }
      permissionNeeded = !AXIsProcessTrusted()
      focused = true
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
      voice.cancel()
      if finder.checking || !finder.matches.isEmpty { finder.stop("Focus changed. Search again.") }
    }
    .onDisappear { voice.cancel() }
  }
}
