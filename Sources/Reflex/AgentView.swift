import FreefallCore
import SwiftUI

struct AgentView: View {
  @ObservedObject var agent: AgentSession
  @ObservedObject var voice: Voice
  let close: () -> Void
  @State var prompt: String
  @State private var mode = InputMode.dryRun
  @AppStorage("agentPlanner") private var planner = LocalPlanner.ollama
  @AppStorage("agentLocalModel") private var model = CommandRouter.model
  @State private var saved: [String] = []
  @FocusState private var focused: Bool
  private let mint = Color(red: 0.41, green: 0.95, blue: 0.81)
  private var request: String { prompt.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var key: String { "agent.shortcuts." + agent.bundle }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(nsImage: agent.app.icon ?? NSApp.applicationIconImage).resizable()
          .frame(width: 26, height: 26)
        Text(agent.app.localizedName ?? agent.bundle).font(.headline).lineLimit(1)
        Spacer()
        Label(agent.active ? "Sharing app" : "Capture off",
          systemImage: agent.active ? "record.circle.fill" : "lock")
          .foregroundStyle(agent.active ? Color.orange : mint)
        Button(action: close) { Image(systemName: "xmark") }
          .accessibilityLabel("Close and stop").keyboardShortcut(.cancelAction)
      }
      Picker("Mode", selection: $mode) {
        Text("Simulate").tag(InputMode.dryRun)
        Text("Guide me").tag(InputMode.guide)
        Text("Take action").tag(InputMode.background)
      }.pickerStyle(.segmented).labelsHidden().disabled(agent.active)
      Text(mode == .background
        ? "Your model sees this app’s windows. Actions run immediately. Risky steps may ask first."
        : "Your model can see this app’s windows. Reflex won’t click or type.")
        .font(.callout).foregroundStyle(mode == .background ? Color.orange : Color.secondary)
        .fixedSize(horizontal: false, vertical: true)
      HStack {
        TextField("What should Reflex do here?", text: $prompt)
          .textFieldStyle(.plain).font(.system(size: 16)).focused($focused)
          .disabled(agent.active || voice.active)
        if #available(macOS 26, *) {
          Button {
            if voice.active { voice.release() }
            else {
              if agent.active { agent.stop("Stopped. Review your correction.") }
              voice.begin { prompt = $0 }
            }
          } label: { Image(systemName: voice.active ? "stop.circle.fill" : "mic.fill") }
            .accessibilityLabel(voice.active ? "Finish dictation" : "Stop and dictate")
        }
        Menu {
          Button("Try a navigation sequence") {
            prompt = "Steps: next tab; zoom in; scroll down"
            mode = .dryRun
          }
          Divider()
          Button("Save request for this app") {
            saved = Array(([request] + saved.filter { $0 != request }).prefix(10))
            UserDefaults.standard.set(saved, forKey: key)
          }.disabled(request.isEmpty)
          ForEach(saved, id: \.self) { value in
            Button(String(value.prefix(60))) { prompt = value; mode = .dryRun }
          }
          if !saved.isEmpty {
            Divider()
            Button("Clear saved requests", role: .destructive) {
              saved = []
              UserDefaults.standard.removeObject(forKey: key)
            }
          }
        } label: { Image(systemName: "bookmark") }.fixedSize()
          .disabled(agent.active || voice.active).help("Requests saved locally for this app")
      }.padding(10).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
      HStack {
        Picker("Local server", selection: $planner) {
          ForEach(LocalPlanner.allCases, id: \.self) { Text($0.name).tag($0) }
        }.labelsHidden().fixedSize().disabled(agent.active)
        TextField("Local model", text: $model).disabled(agent.active)
        if agent.active {
          Button("Stop") { agent.stop() }.buttonStyle(.borderedProminent).tint(.red)
        } else {
          Button {
            voice.cancel()
            agent.start(mode: mode, planner: planner, model: model.trimmingCharacters(in: .whitespaces), instruction: request)
          } label: {
            Text(mode == .background ? "Share & run" : mode == .guide ? "Share & guide" : "Share & simulate")
              .fontWeight(.semibold).foregroundStyle(.black)
              .padding(.horizontal, 12).padding(.vertical, 7)
              .background(mode == .background ? Color.orange : mint, in: Capsule())
          }.buttonStyle(.plain)
            .disabled(request.isEmpty || voice.active || model.isEmpty)
        }
      }
      Divider()
      ScrollView {
        Text(voice.active ? voice.feedback : agent.status)
          .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }
      HStack {
        Text(agent.activity.joined(separator: "   ")).lineLimit(1).truncationMode(.head)
        Spacer()
        if let ms = agent.elapsed { Text("First result · \(ms) ms").monospacedDigit() }
      }.font(.caption).foregroundStyle(mint)
    }
    .padding(18).frame(width: 560, height: 320)
    .background(Color(red: 0.06, green: 0.1, blue: 0.14), in: RoundedRectangle(cornerRadius: 20))
    .environment(\.colorScheme, .dark)
    .onAppear {
      saved = UserDefaults.standard.stringArray(forKey: key) ?? []
      focused = true
    }
  }
}
