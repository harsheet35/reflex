import SwiftUI

struct DesktopView: View {
  @ObservedObject var desktop: DesktopController
  @ObservedObject var voice: Voice
  let guideFor: NSRunningApplication?
  @State private var text = ""
  @State private var expanded = false
  @AppStorage("localCommandSuggestions") private var local = true
  @AppStorage("agentPreviews") private var agentPreviews = false
  @FocusState private var focused: Bool
  private let accent = Color(red: 0.41, green: 0.95, blue: 0.81)
  private var feedback: String { voice.feedback.isEmpty ? desktop.status : voice.feedback }
  private var listHeight: CGFloat { CGFloat(min(5, desktop.controls.count)) * 34 }
  private var height: CGFloat {
    if !desktop.documents.isEmpty { return 155 + CGFloat(desktop.documents.count) * 37 }
    if desktop.insertion != nil { return 232 }
    if desktop.pendingView != nil || desktop.viewReceipt != nil { return 160 }
    if desktop.guide != nil { return 166 }
    if !desktop.controls.isEmpty { return 120 + listHeight }
    if expanded { return 205 }
    if desktop.suggestion != nil || desktop.target != nil || desktop.needsAccess { return 150 }
    return feedback.isEmpty ? 64 : 122
  }
  private func submit(_ command: String) {
    expanded = false
    if desktop.guide == nil, command.lowercased().hasPrefix("locate "), ScreenLabel.query(command) != nil {
      desktop.openAgent(command)
      return
    }
    if desktop.guide == nil, command.lowercased().hasPrefix("agent ") {
      desktop.openAgent(String(command.dropFirst(6)))
      return
    }
    if desktop.guide != nil {
      text = ""
      desktop.follow(command)
      return
    }
    text = DesktopCommand(command) == .controls ? "" : command
    desktop.submit(command, useModel: local)
  }
  private func tool(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(
        width: 32, height: 32
      )
      .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(name).help(name)
  }
  var body: some View {
    VStack(spacing: 6) {
      HStack(spacing: 7) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 43, height: 43)
          .accessibilityLabel("Reflex")
        TextField(
          desktop.guide == nil ? "Try “Locate Search”" : "Next, back or a button name",
          text: Binding(
            get: { text },
            set: {
              guard text != $0 else { return }
              if desktop.guide == nil { desktop.reset() } else { voice.cancel() }
              expanded = false
              text = $0
            })
        )
        .focused($focused).textFieldStyle(.plain).font(.system(size: 17))
        .onSubmit { if !voice.active && !desktop.thinking { submit(desktop.suggestion ?? text) } }
        if desktop.thinking {
          ProgressView().controlSize(.small)
          tool("Stop", "stop.fill") { desktop.reset() }
        } else {
          if desktop.guide != nil {
            if !text.isEmpty {
              Button {
                submit(text)
              } label: {
                Label("Apply", systemImage: "return").font(.system(size: 13, weight: .semibold))
                  .padding(.horizontal, 12).frame(height: 32).background(accent, in: Capsule())
              }.buttonStyle(.plain).foregroundStyle(.black).help("Apply this follow-up (Return)")
            } else if #available(macOS 26, *) {
              Button {
                if voice.active {
                  voice.cancel()
                } else {
                  text = ""
                  voice.begin(live: true) { [weak desktop] command in desktop?.follow(command) }
                }
              } label: {
                Label(
                  voice.active ? "Listening" : "Live voice",
                  systemImage: voice.active ? "stop.circle.fill" : "waveform"
                )
                .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 10).frame(
                  height: 32
                )
                .background(voice.active ? accent : accent.opacity(0.14), in: Capsule())
              }.buttonStyle(.plain).foregroundStyle(voice.active ? Color.black : accent)
                .accessibilityLabel(voice.active ? "Stop listening" : "Live voice")
                .help("Listen on this Mac for up to one minute. Say Stop to end guidance.")
            }
          } else if #available(macOS 26, *) {
            tool(
              voice.active ? "Finish dictation" : "Dictate command",
              voice.active ? "stop.circle.fill" : "mic.fill"
            ) {
              if voice.active {
                voice.release()
              } else {
                desktop.reset()
                expanded = false
                voice.begin(final: submit)
              }
            }.foregroundStyle(voice.active ? accent : .white)
          }
          if desktop.guide == nil && !text.isEmpty && !voice.active && desktop.suggestion == nil
            && desktop.target == nil && desktop.documents.isEmpty && desktop.pendingView == nil
            && desktop.viewReceipt == nil && desktop.insertion == nil
          {
            tool("Preview", "arrow.up.circle.fill") { submit(desktop.suggestion ?? text) }
              .foregroundStyle(accent)
          }
          if !voice.active && (text.isEmpty || (desktop.guide == nil && desktop.showing))
            && desktop.controls.isEmpty
          {
            tool("Show controls", "scope") { submit("Show controls") }
              .foregroundStyle(desktop.showing ? accent : .white)
          }
          if text.isEmpty && !voice.active && desktop.guide == nil && desktop.source != .current,
            Bundle.main.url(forResource: "session", withExtension: "py") != nil {
            Button("Agent") { desktop.openAgent("") }
              .buttonStyle(.plain).font(.system(size: 13, weight: .semibold))
              .foregroundStyle(accent).padding(.horizontal, 12).frame(height: 32)
              .background(accent.opacity(0.12), in: Capsule())
              .help("Preview a task in this app")
          }
          tool("Commands and settings", expanded ? "chevron.up" : "ellipsis") {
            desktop.reset()
            expanded.toggle()
          }.disabled(voice.active)
        }
        tool("Close", "xmark") { desktop.close() }.keyboardShortcut(.cancelAction)
      }.padding(.leading, 10).padding(.trailing, 12).frame(height: 64)
        .background(
          LinearGradient(
            colors: [
              Color(red: 0.075, green: 0.18, blue: 0.2), Color(red: 0.06, green: 0.08, blue: 0.13),
            ], startPoint: .leading, endPoint: .trailing), in: Capsule()
        )
        .overlay(
          Capsule().strokeBorder(focused ? accent.opacity(0.6) : .white.opacity(0.24), lineWidth: 1))
      if height > 64 {
        VStack(alignment: .leading, spacing: 8) {
          if expanded {
            if desktop.source != NSRunningApplication.current, Bundle.main.url(forResource: "session", withExtension: "py") != nil {
              Button { desktop.openAgent(text) } label: {
                HStack {
                  Label("Agent", systemImage: "sparkles").foregroundStyle(accent)
                  Text("Simulate, guide or act in " + (desktop.source?.localizedName ?? "this app"))
                    .lineLimit(1)
                  Spacer()
                  Image(systemName: "chevron.right")
                }.padding(.vertical, 5)
              }.buttonStyle(.plain)
            }
            HStack {
              Button("Files") { desktop.route?(.files, "") }
              Button("Routines") { desktop.route?(.workspaces, "") }
              Button("Sandbox") { desktop.route?(.sandbox, "") }
              if desktop.source?.bundleIdentifier == "com.apple.finder" {
                Menu("Finder") {
                  Button("Open selected files") { submit("Open selected files") }
                  Divider()
                  ForEach(FinderViewMode.allCases, id: \.self) { mode in
                    Button(mode.label.capitalized) { submit("Use " + mode.label) }
                  }
                }.fixedSize()
              } else if desktop.source?.bundleIdentifier == "com.apple.TextEdit" {
                Button("Insert text") {
                  text = "Type "
                  expanded = false
                  focused = true
                }
              } else if let sample = desktop.suggestedSwitch {
                Button(sample) { submit(sample) }
              }
            }.controlSize(.large)
            HStack {
              Toggle("Local Ollama suggestions", isOn: $local).toggleStyle(.switch).controlSize(
                .small
              )
              .help("Only unrecognized requests go to \(CommandRouter.model) on localhost.")
              Spacer()
              Toggle("Agent previews", isOn: $agentPreviews).toggleStyle(.switch).controlSize(
                .small
              )
              .help("Allow local apps to request a Finder preview. You confirm every open.")
              Spacer()
              Text(desktop.shortcut).foregroundStyle(.secondary)
            }
          } else {
            if let guide = desktop.guide {
              HStack {
                Text(guide.progress).monospacedDigit().foregroundStyle(accent)
                Text(desktop.showing ? guide.name : desktop.status).font(.headline).lineLimit(1)
                Spacer()
                Button("Back") {
                  text = ""
                  desktop.follow("back")
                }.disabled(guide.index == 0)
                  .keyboardShortcut(.leftArrow, modifiers: .command)
                Button("Next") {
                  text = ""
                  desktop.follow("next")
                }.disabled(
                  guide.index + 1 == guide.steps.count
                )
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
                Button("Stop") {
                  text = ""
                  desktop.reset()
                }
              }
              ProgressView(value: Double(guide.index + 1), total: Double(guide.steps.count)).tint(
                accent)
            }
            Text(feedback).font(.system(size: 14, weight: .medium)).lineLimit(2)
              .truncationMode(voice.active ? .head : .tail).accessibilityAddTraits(
                .updatesFrequently)
            if !desktop.controls.isEmpty {
              ScrollView {
                VStack(spacing: 0) {
                  ForEach(desktop.controls, id: \.self) { name in
                    Button {
                      text = ""
                      desktop.preview("Highlight " + name)
                    } label: {
                      HStack {
                        Image(systemName: "scope").foregroundStyle(accent)
                        Text(name).lineLimit(1)
                        Spacer()
                        Text("Highlight").foregroundStyle(.secondary)
                      }.frame(height: 34).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Highlight " + name)
                  }
                }
              }.frame(height: listHeight)
            } else if !desktop.documents.isEmpty {
              let files = desktop.documents
              ForEach(Array(files.enumerated()), id: \.element.id) { index, document in
                HStack {
                  Image(
                    systemName: index < (desktop.openingIndex ?? 0)
                      ? "checkmark.circle.fill" : "doc"
                  )
                  .foregroundStyle(accent)
                  Text(document.file.url.lastPathComponent).font(.headline).lineLimit(1)
                    .truncationMode(.middle)
                    .help(document.file.url.path)
                  Spacer()
                  Text(document.app).foregroundStyle(.secondary)
                }.frame(height: 29)
              }
              HStack {
                if desktop.thinking {
                  Text("Stop skips remaining files.").foregroundStyle(.secondary)
                  Spacer()
                  Button("Stop opening") { desktop.close() }
                } else {
                  Text("Local · No model calls").foregroundStyle(.secondary)
                  Spacer()
                  Button("Cancel") {
                    text = ""
                    desktop.reset()
                  }
                  Button(files.count == 1 ? "Open in " + files[0].app : "Open \(files.count) files")
                  { desktop.confirmDocuments(files) }
                  .keyboardShortcut(.return, modifiers: .command)
                  .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
                }
              }
            } else if let proposal = desktop.insertion {
              ScrollView {
                Text(verbatim: proposal.text).font(.body.monospaced())
                  .frame(maxWidth: .infinity, alignment: .leading)
              }.frame(height: 66)
              HStack {
                Label("Freefall · On this Mac", systemImage: "lock").foregroundStyle(accent)
                Spacer()
                Button("Cancel") {
                  text = ""
                  desktop.reset()
                }
                Button("Insert text") { desktop.confirmInsertion(proposal) }
                  .keyboardShortcut(.return, modifiers: .command)
                  .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
              }
            } else if let change = desktop.pendingView {
              HStack(spacing: 10) {
                Text(change.from.label.capitalized).foregroundStyle(.secondary)
                Image(systemName: "arrow.right").foregroundStyle(accent)
                Text(change.to.label.capitalized).fontWeight(.semibold)
                Spacer()
                Button("Cancel") {
                  text = ""
                  desktop.reset()
                }
                Button("Confirm view") { desktop.confirmView(change) }
                  .keyboardShortcut(.return, modifiers: .command)
                  .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
              }
            } else if let receipt = desktop.viewReceipt {
              HStack {
                Label("Finder confirmed the change", systemImage: "checkmark.circle.fill")
                  .foregroundStyle(accent)
                Spacer()
                Button("Preview restore") {
                  text = "Use " + receipt.from.label
                  desktop.restoreView(receipt)
                }.help("Check Finder before restoring " + receipt.from.label)
                Button("Done") {
                  text = ""
                  desktop.reset()
                }
              }
            } else if let target = desktop.target {
              HStack {
                Button("Confirm switch to \(target.localizedName ?? "app")") { desktop.confirm() }
                  .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
                  .keyboardShortcut(.return, modifiers: .command)
                Button("Switch & show controls") { desktop.confirm(guide: true) }
                  .help("Switch apps and list visible buttons on this Mac")
                Button("Cancel") { desktop.reset() }
              }
            } else if let suggestion = desktop.suggestion {
              HStack {
                Label(suggestion, systemImage: "sparkles").foregroundStyle(accent).lineLimit(1)
                Spacer()
                Button("Edit") {
                  text = suggestion
                  desktop.reset()
                  focused = true
                }
                Button("Preview") { submit(suggestion) }
              }
            } else if desktop.needsAccess {
              Button("Allow Accessibility…") {
                desktop.close()
                _ = AXIsProcessTrustedWithOptions(
                  ["AXTrustedCheckOptionPrompt": true] as CFDictionary)
              }
            }
          }
        }.padding(.horizontal, 16).frame(
          maxWidth: .infinity, minHeight: height - 70, maxHeight: height - 70, alignment: .leading
        )
        .background(
          Color(red: 0.07, green: 0.1, blue: 0.14).opacity(0.97),
          in: RoundedRectangle(cornerRadius: 17)
        )
        .padding(.horizontal, 10)
      }
    }.frame(width: 560, height: height, alignment: .top)
      .environment(\.colorScheme, .dark)
      .onChange(of: desktop.guide != nil) { text = "" }
      .onChange(of: height) { desktop.resize(height: height) }
      .task {
        await Task.yield()
        focused = true
        if let guideFor, desktop.source == guideFor, !Task.isCancelled, text.isEmpty {
          desktop.preview("Show controls")
        }
      }
  }
}
