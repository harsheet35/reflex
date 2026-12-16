import AVFoundation
import SwiftUI

struct Welcome: View {
  let shortcut: String
  let ready: Bool
  let finish: (Bool) -> Void
  @State private var access = AXIsProcessTrusted()
  @State private var capture = CGPreflightScreenCaptureAccess()
  @State private var microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
  private let mint = Color(red: 0.41, green: 0.95, blue: 0.81)

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 14) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 62, height: 62)
        VStack(alignment: .leading, spacing: 4) {
          Text("Welcome to Reflex").font(.title.bold())
          Text(shortcut.isEmpty ? "Quit other Reflex builds to free the shortcut." :
            "Press " + shortcut + " over any app to open the command bar.")
        }
      }
      VStack(alignment: .leading, spacing: 10) {
        Text("Try changing your mind").font(.headline)
        Text("Preview moving #42 to Review. Choose Done instead, then confirm or press Esc. This sample stays on your Mac.")
          .fixedSize(horizontal: false, vertical: true)
        Button { finish(true) } label: {
          Text(ready ? "Preview a move" : "Loading board…").fontWeight(.semibold)
            .foregroundStyle(.black).padding(.horizontal, 16).padding(.vertical, 9)
            .background(mint, in: Capsule())
        }.buttonStyle(.plain).disabled(!ready)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
        .background(mint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
      Text("Use Reflex in other apps").font(.headline)
      Text("Open Calculator, press " + (shortcut.isEmpty ? "the shortcut" : shortcut) + " and type “Locate 7”. Press Return, then choose Highlight. Only Screen Recording is needed.")
        .font(.callout).fixedSize(horizontal: false, vertical: true)
      Text("Optional permissions").fontWeight(.medium).foregroundStyle(mint)
      permission("Accessibility", "Highlight and press named controls", access, "Privacy_Accessibility") {
        if !AXIsProcessTrusted() {
          let key = "AXTrustedCheckOptionPrompt"
          _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
      }
      permission("Screen Recording", "Read app windows for visual requests", capture, "Privacy_ScreenCapture") {
        _ = CGRequestScreenCaptureAccess()
      }
      if #available(macOS 26, *) {
        permission("Microphone", "Dictate commands on this Mac", microphone, "Privacy_Microphone") {
          AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
      }
      Divider()
      HStack {
        Text("Reopen Reflex after changing access.").font(.callout).foregroundStyle(.secondary)
        Spacer()
        Button("Done") { finish(false) }
      }
    }.padding(28).frame(width: 510)
      .background(Color(red: 0.06, green: 0.1, blue: 0.14)).environment(\.colorScheme, .dark)
      .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
        access = AXIsProcessTrusted()
        capture = CGPreflightScreenCaptureAccess()
        microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
      }
  }

  private func permission(_ title: String, _ detail: String, _ granted: Bool, _ pane: String,
                          request: @escaping () -> Void) -> some View {
    HStack {
      VStack(alignment: .leading) {
        Text(title).fontWeight(.medium)
        Text(detail).foregroundStyle(.secondary).font(.callout)
      }
      Spacer()
      if granted {
        Label("Ready", systemImage: "checkmark.circle").foregroundStyle(mint)
      } else {
        Button("Allow") {
          request()
          if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) {
            NSWorkspace.shared.open(url)
          }
        }.accessibilityLabel("Allow " + title)
      }
    }
  }
}
