import AppKit
import Carbon
import SwiftUI

@MainActor
final class QuickFind: NSObject, NSApplicationDelegate, NSWindowDelegate, ObservableObject {
  @Published private(set) var registered = false
  @Published private(set) var desktopRegistered = false
  @Published private(set) var workspacesRegistered = false
  let routines = Bundle.main.bundleIdentifier?.hasSuffix(".Routines") == true
  @Published private(set) var commandRegistered = false
  @Published var sandboxDraft: String?
  private var commandKey: EventHotKeyRef?
  private weak var sandboxWindow: NSWindow?
  private var workspaceKey: EventHotKeyRef?
  private let workspaces = WorkspaceController()
  private var workspacePanel: NSPanel?
  private let desktop = DesktopController()
  private var desktopKey: EventHotKeyRef?
  let finder = FinderController()
  private var panel: NSPanel?
  private var key: EventHotKeyRef?
  private var handler: EventHandlerRef?
  private var previousApp: NSRunningApplication?

  @objc private func previewRequest(_ notification: Notification) {
    guard UserDefaults.standard.bool(forKey: "agentPreviews"), NSApp.modalWindow == nil else {
      return
    }
    desktop.requestSelectionReview()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(previewRequest(_:)),
      name: Notification.Name("io.github.harsheet35.Reflex.reviewSelection"), object: nil,
      suspensionBehavior: .drop)
    finder.onDocumentResult = { [weak self] result in
      guard let self else { return }
      desktop.showReceipt(result, at: panel?.frame)
    }
    desktop.route = { [weak self] destination, text in
      guard let self else { return }
      desktop.close()
      switch destination {
      case .files: toggle(command: text)
      case .workspaces: toggleWorkspaces(command: text)
      case .sandbox:
        NSApp.activate()
        sandboxWindow?.makeKeyAndOrderFront(nil)
        sandboxDraft = text
      case .desktop: break
      }
    }
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let result = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, context in
        guard let context, let event else { return OSStatus(eventNotHandledErr) }
        var id = EventHotKeyID()
        guard
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr, id.signature == 0x5246_4C58,
          (1...4).contains(id.id)
        else { return OSStatus(eventNotHandledErr) }
        let shortcut = id.id
        MainActor.assumeIsolated {
          let owner = Unmanaged<QuickFind>.fromOpaque(context).takeUnretainedValue()
          switch shortcut {
          case 3: owner.toggleWorkspaces()
          case 2, 4: owner.toggleDesktop()
          default: owner.toggle()
          }
        }
        return noErr
      }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    guard result == noErr else { return }
    commandRegistered =
      RegisterEventHotKey(
        UInt32(kVK_ANSI_J), UInt32(cmdKey | optionKey | controlKey),
        EventHotKeyID(signature: 0x5246_4C58, id: 4), GetApplicationEventTarget(), 0, &commandKey)
      == noErr
    workspacesRegistered =
      RegisterEventHotKey(
        UInt32(routines ? kVK_ANSI_R : kVK_ANSI_W), UInt32(cmdKey | optionKey | controlKey),
        EventHotKeyID(signature: 0x5246_4C58, id: 3), GetApplicationEventTarget(), 0, &workspaceKey)
      == noErr
    registered =
      RegisterEventHotKey(
        UInt32(kVK_ANSI_F), UInt32(cmdKey | optionKey | controlKey),
        EventHotKeyID(signature: 0x5246_4C58, id: 1), GetApplicationEventTarget(), 0, &key) == noErr
    desktopRegistered =
      RegisterEventHotKey(
        UInt32(kVK_ANSI_K), UInt32(cmdKey | optionKey | controlKey),
        EventHotKeyID(signature: 0x5246_4C58, id: 2), GetApplicationEventTarget(), 0, &desktopKey)
      == noErr
    desktop.shortcut = commandRegistered ? "⌃⌥⌘J" : (desktopRegistered ? "⌃⌥⌘K" : "")
  }

  func launchBar() {
    guard sandboxWindow == nil,
      let window = NSApp.windows.first(where: { $0.title == "Reflex" && !($0 is NSPanel) })
    else { return }
    sandboxWindow = window
    guard UserDefaults.standard.bool(forKey: "welcomeComplete") else { return }
    desktop.toggle()
    window.orderOut(nil)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows visible: Bool)
    -> Bool
  {
    if !visible {
      toggleDesktop()
      return false
    }
    return true
  }

  func applicationWillTerminate(_ notification: Notification) {
    desktop.close()
    DistributedNotificationCenter.default().removeObserver(self)
    if let commandKey { UnregisterEventHotKey(commandKey) }
    if let workspaceKey { UnregisterEventHotKey(workspaceKey) }
    if let desktopKey { UnregisterEventHotKey(desktopKey) }
    if let key { UnregisterEventHotKey(key) }
    if let handler { RemoveEventHandler(handler) }
  }

  func toggleWorkspaces(command: String = "") {
    guard NSApp.modalWindow == nil else { return }
    if workspacePanel != nil {
      workspaces.cancel()
      hideWorkspaces()
      return
    }
    desktop.close()
    if panel?.isKeyWindow == true { dismiss() }
    let window = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 550, height: 484),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "Reflex Workspaces"
    window.isFloatingPanel = true
    window.hidesOnDeactivate = true
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.delegate = self
    window.contentView = NSHostingView(
      rootView: WorkspaceView(controller: workspaces, initialCommand: command) { [weak self] in
        self?.hideWorkspaces()
      })
    window.center()
    workspacePanel = window
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func hideWorkspaces() {
    let window = workspacePanel
    workspacePanel = nil
    window?.delegate = nil
    window?.orderOut(nil)
  }

  func windowDidResignKey(_ notification: Notification) {
    guard !workspaces.choosingFolder, notification.object as? NSPanel === workspacePanel else {
      return
    }
    if !workspaces.focusing { workspaces.cancel() }
    hideWorkspaces()
  }

  func toggleDesktop() {
    guard NSApp.modalWindow == nil else { return }
    if panel?.isKeyWindow == true {
      finder.reset()
      panel?.orderOut(nil)
      previousApp = nil
    }
    desktop.toggle()
  }

  func toggle(command: String = "") {
    desktop.close()
    if panel?.isKeyWindow == true {
      dismiss()
      return
    }
    guard NSApp.modalWindow == nil else { return }

    if panel == nil {
      let window = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 650, height: 390),
        styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered,
        defer: false)
      window.title = "Reflex · Quick Find"
      window.isFloatingPanel = true
      window.hidesOnDeactivate = true
      window.isReleasedWhenClosed = false
      window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
      window.contentView = NSHostingView(
        rootView: FinderView(finder: finder) { [weak self] in
          self?.dismiss()
        })
      window.minSize = NSSize(width: 540, height: 444)
      window.setContentSize(NSSize(width: 660, height: 420))
      window.center()
      panel = window
    }
    let front = NSWorkspace.shared.frontmostApplication
    previousApp =
      front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
    NSApp.activate()
    panel?.makeKeyAndOrderFront(nil)
    if !command.isEmpty { finder.draft = command }
  }

  func dismiss() {
    finder.reset()
    panel?.orderOut(nil)
    previousApp?.activate()
    previousApp = nil
  }
}
