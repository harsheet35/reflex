import AVFoundation
import FreefallCore
import SwiftUI

struct AgentView: View {
  @ObservedObject var agent: AgentSession
  @ObservedObject var voice: Voice
  let close: () -> Void
  @State var prompt: String
  @State private var mode = InputMode.dryRun
  @AppStorage("agentPlanner") private var planner = Planner.ollama
  @State private var model = ""
  @State private var settings = false
  @State private var pending: PlannerRequest?
  @State private var useVision = false
  @State private var listening = false
  @AppStorage("speakAgentReplies") private var speak = false
  @State private var speaker = AVSpeechSynthesizer()

  @available(macOS 26, *)
  private func toggleHandsFree() {
    speaker.stopSpeaking(at: .immediate)
    if listening {
      voice.cancel()
      if agent.active { agent.stop() }
      listening = false
      return
    }
    if agent.active { agent.stop() }
    pending = nil
    voice.cancel()
    mode = .guide
    listening = true
    voice.begin(live: true) { input in
      let command = Guide.normalized(input)
      if ["stop", "cancel", "done"].contains(command) {
        toggleHandsFree()
        return
      }
      guard !speaker.isSpeaking else { return }
      if let scan = ScreenLabel.query(command) {
        if agent.active { agent.stop() }
        prompt = command
        agent.scan(scan)
      } else if let target = ControlSequence(command) {
        if agent.active { agent.stop() }
        prompt = command
        agent.preview(target, mode: .guide)
      } else {
        prompt = input
      }
    }
  }

  private var control: ControlSequence? { useVision ? nil : ControlSequence(request) }
  private var scan: String? { useVision || mode == .background ? nil : ScreenLabel.query(request) }
  private var plan: PlannerRequest {
    PlannerRequest(provider: planner, model: model.trimmingCharacters(in: .whitespaces),
                   instruction: request, mode: mode, bundle: agent.bundle)
  }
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
        Label(agent.local ? "On device" : agent.active ? "Sharing app" : "Capture off",
          systemImage: agent.active ? "record.circle.fill" : "lock")
          .foregroundStyle(agent.active ? Color.orange : mint)
        if #available(macOS 26, *) {
          Button(listening ? "End voice" : "Live voice") { toggleHandsFree() }
            .disabled(voice.active && !listening)
            .help("Listen for one minute. Say Locate followed by visible text, or Stop.")
        }
        Button {
          speak.toggle()
          if !speak { speaker.stopSpeaking(at: .immediate) }
        } label: { Image(systemName: speak ? "speaker.wave.2.fill" : "speaker.slash") }
          .help(speak ? "Mute spoken replies" : "Speak replies aloud")
          .accessibilityLabel(speak ? "Mute spoken replies" : "Speak replies aloud")
        Button(action: close) { Image(systemName: "xmark") }
          .accessibilityLabel("Close and stop").keyboardShortcut(.cancelAction)
      }
      Picker("Mode", selection: $mode) {
        Text("Simulate").tag(InputMode.dryRun)
        Text("Guide me").tag(InputMode.guide)
        Text("Take action").tag(InputMode.background)
      }.pickerStyle(.segmented).labelsHidden().disabled(agent.active || listening)
      Text(listening ? "Local guide · Say “Locate” and a visible label, or “Stop”. No clicks or model calls." : scan != nil ? "Read one app window locally and highlight matching text. No input is sent." : control != nil
        ? "Find a named button or link locally. Take action requires confirmation."
        : plan.navigation
        ? (mode == .background ? "Reflex captures this app locally and runs the steps immediately." : "Reflex captures this app locally. No clicks or keystrokes will be sent.")
        : mode == .background
        ? "Your model sees this app’s windows. Actions run immediately. Risky steps may ask first."
        : "Your model can see this app’s windows. Reflex won’t click or type.")
        .font(.callout).foregroundStyle(mode == .background ? Color.orange : Color.secondary)
        .fixedSize(horizontal: false, vertical: true)
      HStack {
        TextField("Try “Locate Search” or “Click Next”", text: $prompt)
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
            .disabled(listening)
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
        if control != nil || scan != nil {
          Label(scan == nil ? "Local controls" : "Read text", systemImage: "scope")
          Spacer()
          if !agent.active {
            Button(scan == nil ? "Use vision" : "Use model") { useVision = true }
          }
        } else {
          Picker("Provider", selection: $planner) {
            ForEach(Planner.allCases, id: \.self) { provider in
              Text(provider.name).tag(provider)
              if provider == .vllm { Divider() }
            }
          }.labelsHidden().fixedSize().disabled(agent.active)
          TextField("Model ID", text: $model).disabled(agent.active)
          if planner.hosted {
            Button { settings = true } label: { Image(systemName: "gearshape") }
              .disabled(agent.active).help("Provider key and model rates")
              .popover(isPresented: $settings) { PlannerSettings(plan: plan) }
          }
        }
        if agent.active {
          if agent.confirmation != nil {
            Button("Confirm press") { agent.confirmControl() }.buttonStyle(.borderedProminent)
          }
          Button("Stop") { agent.stop() }.buttonStyle(.borderedProminent).tint(.red)
        } else {
          Button {
            voice.cancel()
            if let scan { agent.scan(scan); return }
            if let control { agent.preview(control, mode: mode); return }
            if !plan.navigation { UserDefaults.standard.set(plan.model, forKey: planner.modelKey) }
            if plan.hosted { pending = plan } else { agent.start(plan) }
          } label: {
            Text(scan != nil ? "Highlight" : control != nil ? "Preview" : plan.hosted ? "Review sharing" : mode == .background ? "Run" : mode == .guide ? "Guide" : "Simulate")
              .fontWeight(.semibold).foregroundStyle(.black)
              .padding(.horizontal, 12).padding(.vertical, 7)
              .background(mode == .background ? Color.orange : mint, in: Capsule())
          }.buttonStyle(.plain)
            .disabled(request.isEmpty || voice.active || (control == nil && scan == nil && !plan.ready) || pending != nil)
        }
      }
      if let approval = pending, approval == plan, !voice.active {
        Text("Share this request, app screenshots and accessibility data with " + planner.name + "? Multiple calls may incur charges.")
          .font(.callout).fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Cancel") { pending = nil }
          Button("Share once") {
            pending = nil
            agent.start(plan, approved: approval)
          }.buttonStyle(.borderedProminent)
        }
      } else {
        Text(agent.active ? agent.meter : scan != nil ? "Local capture · No model calls" : control != nil ? "Accessibility · No screenshots or model calls" : plan.navigation ? "Local shortcut · No model needed" :
          plan.hosted ? "Cloud · Approval required for each request" : "Local server")
          .font(.caption).foregroundStyle(mint)
      }
      if request.isEmpty && !voice.active && !agent.active {
        HStack {
          ForEach(["Locate Search", "Click Next", "Zoom in"], id: \.self) { example in
            Button(example) { prompt = example; focused = true }
              .help("Fill the command field without running it")
          }
        }
      }
      Divider()
      ScrollView {
        Text(listening ? voice.feedback + "\n" + agent.status : voice.active ? voice.feedback : agent.status + (agent.active || agent.meter.isEmpty ? "" : "\n" + agent.meter))
          .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }
      HStack {
        Text(agent.activity.joined(separator: "   ")).lineLimit(1).truncationMode(.head)
        Spacer()
        if let ms = agent.elapsed { Text("First result · \(ms) ms").monospacedDigit() }
      }.font(.caption).foregroundStyle(mint)
    }
    .padding(18).frame(width: 560, height: 406)
    .background(Color(red: 0.06, green: 0.1, blue: 0.14), in: RoundedRectangle(cornerRadius: 20))
    .environment(\.colorScheme, .dark)
    .onChange(of: request) { _, _ in useVision = false }
    .onChange(of: planner) { _, next in model = next.savedModel }
    .onChange(of: voice.active) { _, active in
      pending = nil
      if !active { listening = false }
    }
    .onChange(of: agent.status) { _, text in
      guard speak, !text.isEmpty, !text.hasSuffix("…") else { return }
      speaker.stopSpeaking(at: .immediate)
      if listening {
        let found = text.hasPrefix("Found") || text.hasPrefix("Showing")
        speaker.speak(AVSpeechUtterance(string: found ? "Highlighted." : "Check the panel."))
      } else {
        speaker.speak(AVSpeechUtterance(string: String(text.prefix(400))))
      }
    }
    .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
      if listening && !agent.app.isActive {
        voice.cancel()
        listening = false
        speaker.stopSpeaking(at: .immediate)
      }
    }
    .onDisappear { speaker.stopSpeaking(at: .immediate); voice.cancel() }
    .onChange(of: plan) { _, _ in pending = nil }
    .onAppear {
      model = planner.savedModel
      saved = UserDefaults.standard.stringArray(forKey: key) ?? []
      focused = true
    }
  }
}

private struct PlannerSettings: View {
  let plan: PlannerRequest
  @State private var secret = ""
  @State private var input = ""
  @State private var output = ""
  @State private var status = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(plan.provider.name).font(.headline)
      SecureField("Personal API key", text: $secret)
      HStack {
        Button("Save to Keychain") {
          do {
            try plan.provider.save(secret.trimmingCharacters(in: .whitespacesAndNewlines))
            secret = ""
            status = "Saved on this Mac."
          } catch { status = "Keychain unavailable." }
        }.disabled(secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || secret.utf8.count > 4096)
        Button("Remove key", role: .destructive) {
          do {
            try plan.provider.removeKey()
            secret = ""
            status = "Key removed."
          } catch { status = "Couldn’t remove key." }
        }
      }
      Divider()
      Text(plan.model.isEmpty ? "Enter a model ID to set rates." : "USD per million tokens · " + plan.model)
      HStack {
        TextField("Input", text: $input)
        TextField("Output", text: $output)
        Button("Save rates") {
          let rates = [input, output]
          guard rates.allSatisfy({ $0.isEmpty }) || rates.allSatisfy({
            guard let n = Double($0) else { return false }
            return n.isFinite && n >= 0
          }) else { status = "Enter two prices or clear both."; return }
          UserDefaults.standard.set(rates, forKey: plan.rateKey)
          status = input.isEmpty ? "Prices cleared." : "Prices saved."
        }
      }.disabled(plan.model.isEmpty)
      Text(status.isEmpty ? "Estimates exclude caching discounts and extra fees." : status).font(.caption)
    }.padding().frame(width: 340)
      .onAppear {
        input = plan.rates.first ?? ""
        output = plan.rates.last ?? ""
      }
  }
}
