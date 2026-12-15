import SwiftUI

struct WorkspaceView: View {
  @ObservedObject var controller: WorkspaceController
  var initialCommand = ""
  let dismiss: () -> Void
  @State private var draft = AppWorkspace()
  @State private var editing = false
  @State private var available: [WorkspaceApp] = []
  @State private var query = ""
  @StateObject private var voice = Voice()
  @State private var folderPath = ""
  private var folder: URL? {
    let path = (folderPath as NSString).expandingTildeInPath
    guard path.hasPrefix("/") else { return nil }
    return URL(fileURLWithPath: path, isDirectory: true)
  }
  @State private var deleting = false
  @FocusState private var focused: Bool

  private func replayMatch(_ input: String) -> AppWorkspace? {
    guard let command = input.wholeMatch(of: /(?i)replay\s+(.+?)[.!?]?/) else { return nil }
    return controller.saved.first {
      $0.routine != nil && $0.name.caseInsensitiveCompare(String(command.1)) == .orderedSame
    }
  }

  private func replay(_ item: AppWorkspace) {
    draft = item
    controller.replay(item.id)
  }

  private func submit(_ text: String) {
    voice.cancel()
    query = text
    if let item = replayMatch(text) {
      replay(item)
    } else if let routine = Routine(text, saved: controller.saved) {
      draft = routine.workspace
      controller.review(routine, folder: folder)
    } else if let item = controller.saved.first(where: {
      $0.name.caseInsensitiveCompare(text) == .orderedSame
    }) {
      review(item)
    }
  }

  private func chooseFolder() {
    let picker = NSOpenPanel()
    picker.canChooseFiles = false
    picker.canChooseDirectories = true
    picker.prompt = "Search here"
    picker.directoryURL = folder
    controller.choosingFolder = true
    defer { controller.choosingFolder = false }
    if picker.runModal() == .OK {
      folderPath = picker.url?.path ?? folderPath
      controller.cancel()
      focused = true
    }
  }

  private func edit(_ item: AppWorkspace) {
    controller.cancel()
    draft = item
    editing = true
    query = ""
    let running = NSWorkspace.shared.runningApplications.compactMap(WorkspaceApp.init)
    available = Dictionary(grouping: running, by: \.id).values.compactMap {
      $0.count == 1 ? $0.first : nil
    }
    .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    focused = true
  }

  private func review(_ item: AppWorkspace, save: Bool = false) {
    draft = item
    controller.review(item, save: save)
    if !controller.preview.isEmpty { editing = false }
  }

  private func back() {
    if voice.active {
      voice.cancel()
      return
    }
    if deleting {
      deleting = false
      return
    }
    if controller.busy {
      controller.cancel()
      return
    }
    if editing || !controller.preview.isEmpty {
      if let search = controller.search,
        controller.saved.contains(where: { $0.id == draft.id && $0.routine == search })
      {
        query = ""
      }
      controller.cancel()
      editing = false
      focused = true
    } else {
      dismiss()
    }
  }

  private func icon(_ app: WorkspaceApp) -> some View {
    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(
      width: 30, height: 30
    )
    .help(app.url.path)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Label("Workspaces", systemImage: "square.grid.2x2").font(.title2.bold())
        Spacer()
        Button(
          controller.busy || voice.active
            ? "Stop" : (editing || !controller.preview.isEmpty ? "Back" : "Close")
        ) { back() }
        .keyboardShortcut(.cancelAction)
      }
      if !controller.status.isEmpty {
        Text(controller.status).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
      }
      if controller.busy {
        ProgressView().controlSize(.small)
      } else if deleting {
        VStack(alignment: .leading, spacing: 12) {
          Text("Remove “\(draft.name)”?").font(.headline).lineLimit(2)
          Text("This removes the saved workspace. Apps and files stay on your Mac.")
            .foregroundStyle(.secondary)
          Button("Remove workspace", role: .destructive) {
            controller.remove(draft)
            deleting = false
            editing = false
          }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
          .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
      } else if editing {
        editor
      } else if !controller.preview.isEmpty {
        preview
      } else {
        library
      }
      Spacer(minLength: 0)
    }.padding(22).frame(width: 550, height: 484, alignment: .topLeading)
      .onAppear {
        focused = true
        if !initialCommand.isEmpty { submit(initialCommand) }
      }
      .onDisappear { voice.cancel() }
  }

  @ViewBuilder private var library: some View {
    if controller.saved.isEmpty {
      VStack(spacing: 14) {
        Image(systemName: "macwindow.on.rectangle").font(.system(size: 40)).foregroundStyle(.teal)
        Text("Start your routine").font(.title2.bold())
        Text(
          "Pick apps you use together. Reflex opens the missing ones and brings your main app forward."
        )
        .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 320)
        Button("Create workspace") { edit(AppWorkspace()) }.buttonStyle(.borderedProminent)
          .controlSize(.large)
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      let routine = Routine(query, saved: controller.saved)
      let pinned = replayMatch(query)
      let matches = controller.saved.filter {
        if let pinned { return $0.id == pinned.id }
        if let routine { return routine.workspace.id == $0.id }
        return query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
      }
      HStack {
        TextField(
          "Find a workspace or enter a command",
          text: Binding(
            get: { query },
            set: {
              voice.cancel()
              controller.cancel()
              query = $0
            })
        ).focused($focused).controlSize(.large)
          .onSubmit {
            if !voice.active {
              if pinned == nil && routine == nil && matches.count == 1 {
                review(matches[0])
              } else {
                submit(query)
              }
            }
          }
        if #available(macOS 26, *) {
          Button {
            if voice.active {
              voice.release()
            } else {
              controller.cancel()
              voice.begin(final: submit)
            }
          } label: {
            Image(systemName: voice.active ? "stop.fill" : "mic.fill")
          }
          .accessibilityLabel(voice.active ? "Finish dictation" : "Dictate command")
        }
        Button("Preview") { submit(query) }.disabled(
          voice.active
            || (pinned == nil && routine == nil
              && !matches.contains(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }))
        )
      }
      if !voice.feedback.isEmpty { Text(voice.feedback).lineLimit(2) }
      HStack {
        Image(systemName: "folder").foregroundStyle(.secondary).accessibilityHidden(true)
        TextField("Search folder, e.g. ~/Documents", text: $folderPath)
          .onChange(of: folderPath) { controller.cancel() }
          .onSubmit { if routine != nil { submit(query) } }
        Button("Browse…") { chooseFolder() }
        Button("New workspace") { edit(AppWorkspace()) }
      }.disabled(voice.active)
      if let pinned, let rule = pinned.routine {
        Text("Replay uses \(rule.folder.path)").lineLimit(1).truncationMode(.middle)
      } else if let routine, routine.file != nil {
        Text("Preview checks the file before starting \(routine.workspace.name).").foregroundStyle(
          .secondary)
      } else {
        Text(
          controller.saved[0].routine != nil
            ? "Try “Replay \(controller.saved[0].name)”"
            : "Try “Start \(controller.saved[0].name) and find yesterday’s report”"
        ).foregroundStyle(
          .secondary
        ).lineLimit(2)
      }
      ScrollView {
        VStack(spacing: 8) {
          if matches.isEmpty {
            Text("No matching workspace. Use its saved name.").foregroundStyle(.secondary)
          }
          ForEach(matches) { item in
            VStack {
              HStack {
                ForEach(item.apps.prefix(3)) { icon($0) }
                VStack(alignment: .leading) {
                  Text(item.name).font(.headline).lineLimit(1)
                  Text(item.apps.map(\.name).joined(separator: " · ")).foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer()
                Button("Edit") { edit(item) }
                if routine == nil && pinned == nil { Button("Review") { review(item) } }
              }
              if let rule = item.routine, routine == nil {
                Divider()
                HStack {
                  Image(systemName: "bookmark.fill").foregroundStyle(.teal)
                  VStack(alignment: .leading) {
                    Text(rule.title).lineLimit(1)
                    Text(rule.folder.path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                      .truncationMode(.middle)
                  }.help(rule.folder.path)
                  Spacer()
                  Button("Replay") { replay(item) }.buttonStyle(.borderedProminent)
                }
              }
            }.disabled(voice.active).padding(10).background(
              .quaternary, in: RoundedRectangle(cornerRadius: 12))
          }
        }
      }
    }
  }

  private var editor: some View {
    VStack(alignment: .leading, spacing: 10) {
      TextField("Workspace name, like Deep work", text: $draft.name).focused($focused).controlSize(
        .large)
      if let rule = draft.routine {
        HStack {
          Text(rule.title).lineLimit(1)
          Spacer()
          Button("Remove routine") { draft.routine = nil }
        }
      }
      Text("Pick 2 to 5 open apps. The first app gets focus.").foregroundStyle(.secondary)
      HStack {
        Menu("Add app") {
          ForEach(available.filter { app in !draft.apps.contains(where: { $0.id == app.id }) }) {
            app in
            Button(app.name) { draft.apps.append(app) }
          }
        }.frame(width: 140).disabled(draft.apps.count >= 5)
        Spacer()
        if controller.saved.contains(where: { $0.id == draft.id }) {
          Button("Delete workspace", role: .destructive) { deleting = true }
        }
      }
      ScrollView {
        VStack(spacing: 6) {
          ForEach(draft.apps) { app in
            HStack {
              icon(app)
              Text(app.name).lineLimit(1)
              Spacer()
              if draft.apps.first == app {
                Label("Main", systemImage: "star.fill").foregroundStyle(.secondary)
              } else {
                Button("Make main") {
                  draft.apps.removeAll { $0 == app }
                  draft.apps.insert(app, at: 0)
                }
              }
              Button {
                draft.apps.removeAll { $0 == app }
              } label: {
                Image(systemName: "minus.circle")
              }
              .accessibilityLabel("Remove \(app.name)")
            }.padding(6).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
          }
        }
      }
      HStack {
        Spacer()
        Button("Save and review") { review(draft, save: true) }.buttonStyle(.borderedProminent)
          .disabled(
            draft.apps.count < 2
              || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
  }

  private var preview: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(draft.name).font(.title3.bold()).lineLimit(1)
        Spacer()
        let closed = controller.preview.filter { $0.running == nil }.count
        Text(closed == 0 ? "All apps running" : "\(closed) to open").foregroundStyle(.secondary)
      }
      if let rule = controller.search {
        let previous = controller.saved.first { $0.id == draft.id }?.routine
        HStack {
          VStack(alignment: .leading) {
            Text(rule.title).font(.headline).lineLimit(1)
            Text(rule.folder.path).lineLimit(1).truncationMode(.middle).font(.caption)
              .foregroundStyle(.secondary)
          }.help(rule.folder.path)
          Spacer()
          if previous == rule {
            Label("Saved", systemImage: "bookmark.fill").foregroundStyle(.teal)
          } else {
            Button(previous == nil ? "Save routine" : "Replace routine") {
              controller.saveRoutine()
            }
            .help("Save the search and folder on this Mac. Each replay checks for fresh matches.")
          }
        }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          if !controller.files.isEmpty {
            Text(
              controller.files.count == 1
                ? "Path to copy" : "Choose one of \(controller.files.count) files"
            ).font(.headline)
            ForEach(controller.files, id: \.self) { file in
              Button {
                controller.choose(file)
              } label: {
                HStack {
                  Image(
                    systemName: controller.selected == file ? "checkmark.circle.fill" : "circle"
                  )
                  .foregroundStyle(controller.selected == file ? Color.accentColor : .secondary)
                  Text(file.url.path).multilineTextAlignment(.leading).fixedSize(
                    horizontal: false, vertical: true)
                  Spacer()
                }.padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
              }.buttonStyle(.plain).accessibilityAddTraits(
                controller.selected == file ? .isSelected : [])
            }
          }
          ForEach(controller.preview) { step in
            HStack {
              icon(step.app)
              Text(step.app.name).fontWeight(.medium).lineLimit(1).help(step.app.url.path)
              Spacer()
              let main = draft.apps.first == step.app
              Text(
                main
                  ? (step.running == nil ? "Open and focus" : "Bring forward")
                  : (step.running == nil ? "Open in background" : "Already running")
              ).foregroundStyle(.secondary)
            }.padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
          }
        }
      }
      Text("Stop skips remaining steps. Apps already opened stay open.").font(.callout)
        .foregroundStyle(.secondary)
      HStack {
        if controller.files.isEmpty {
          Button("Edit") { edit(draft) }
        } else {
          Text("Replaces clipboard contents").font(.caption)
        }
        Spacer()
        Button(controller.files.isEmpty ? "Start workspace" : "Start and copy path") {
          controller.start()
        }.disabled(!controller.files.isEmpty && controller.selected == nil).buttonStyle(
          .borderedProminent
        )
        .keyboardShortcut(.return, modifiers: .command)
      }
    }
  }
}
