import SwiftUI

struct WorkspaceView: View {
  @ObservedObject var controller: WorkspaceController
  let dismiss: () -> Void
  @State private var draft = AppWorkspace()
  @State private var editing = false
  @State private var available: [WorkspaceApp] = []
  @State private var query = ""
  @State private var deleting = false
  @FocusState private var focused: Bool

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
    if deleting {
      deleting = false
      return
    }
    if controller.busy {
      controller.cancel()
      return
    }
    if editing || !controller.preview.isEmpty {
      controller.cancel()
      editing = false
      query = ""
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
          controller.busy ? "Stop" : (editing || !controller.preview.isEmpty ? "Back" : "Close")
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
      .onAppear { focused = true }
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
      let matches = controller.saved.filter {
        query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
      }
      HStack {
        TextField("Find a workspace", text: $query).focused($focused).controlSize(.large)
          .onSubmit {
            if matches.count == 1 { review(matches[0]) }
          }
        Button("New workspace") { edit(AppWorkspace()) }
      }
      ScrollView {
        VStack(spacing: 8) {
          if matches.isEmpty { Text("No matching workspaces.").foregroundStyle(.secondary) }
          ForEach(matches) { item in
            HStack {
              ForEach(item.apps.prefix(3)) { icon($0) }
              VStack(alignment: .leading) {
                Text(item.name).font(.headline).lineLimit(1)
                Text(item.apps.map(\.name).joined(separator: " · ")).foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              Spacer()
              Button("Edit") { edit(item) }
              Button("Review") { review(item) }
            }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
          }
        }
      }
    }
  }

  private var editor: some View {
    VStack(alignment: .leading, spacing: 10) {
      TextField("Workspace name, like Deep work", text: $draft.name).focused($focused).controlSize(
        .large)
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
      Spacer(minLength: 0)
      Text("Stop skips remaining steps. Apps already opened stay open.").font(.callout)
        .foregroundStyle(.secondary)
      HStack {
        Button("Edit") { edit(draft) }
        Spacer()
        Button("Start workspace") { controller.start() }.buttonStyle(.borderedProminent)
          .keyboardShortcut(.return, modifiers: .command)
      }
    }
  }
}
