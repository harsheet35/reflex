import SwiftUI

struct DesktopView: View {
  @ObservedObject var desktop: DesktopController
  @ObservedObject var voice: Voice
  @State private var text = ""
  @FocusState private var focused: Bool

  private func submit(_ command: String) {
    text = command
    desktop.preview(command)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        if let icon = desktop.source?.icon {
          Image(nsImage: icon).resizable().frame(width: 22, height: 22)
        }
        Text(desktop.source?.localizedName ?? "Desktop").font(.headline)
        Text("·  Reflex Desktop").foregroundStyle(.secondary)
        Spacer()
        Button("Close  esc") { desktop.close() }.keyboardShortcut(.cancelAction)
      }
      HStack {
        TextField(
          "Show Search or Switch to Finder",
          text: Binding(
            get: { text },
            set: {
              desktop.reset()
              text = $0
            })
        ).font(.title3).focused($focused)
          .onSubmit { if !voice.active { submit(text) } }
        if #available(macOS 26, *) {
          Button {
            if voice.active {
              voice.release()
            } else {
              desktop.reset()
              voice.begin(final: submit)
            }
          } label: {
            Image(systemName: voice.active ? "stop.fill" : "mic.fill")
          }.accessibilityLabel(voice.active ? "Finish dictation" : "Dictate command")
        }
        Button("Preview") { submit(text) }.disabled(text.isEmpty || voice.active)
      }.controlSize(.large)
      Text(voice.feedback.isEmpty ? desktop.status : voice.feedback)
        .lineLimit(2).foregroundStyle(.secondary).accessibilityAddTraits(.updatesFrequently)
      HStack {
        if let target = desktop.target {
          Spacer()
          Button("Confirm switch to \(target.localizedName ?? "app")") { desktop.confirm() }
            .buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: .command)
          Button("Cancel") { desktop.reset() }
        } else if desktop.needsAccess {
          Button("Allow Accessibility…") {
            desktop.close()
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
          }
        } else {
          Button("Show Search") { submit("Show Search") }
          if let sample = desktop.suggestedSwitch {
            Button(sample) { submit(sample) }
          }
        }
      }
    }.padding(18).frame(width: 560, height: 190, alignment: .leading).ignoresSafeArea()
      .onAppear { focused = true }
  }
}
