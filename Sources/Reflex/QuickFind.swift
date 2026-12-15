import AppKit
import Carbon
import SwiftUI

@MainActor
final class QuickFind: NSObject, NSApplicationDelegate, ObservableObject {
  @Published private(set) var registered = false
  @Published private(set) var desktopRegistered = false
  private let desktop = DesktopController()
  private var desktopKey: EventHotKeyRef?
  let finder = FinderController()
  private var panel: NSPanel?
  private var key: EventHotKeyRef?
  private var handler: EventHandlerRef?
  private var previousApp: NSRunningApplication?

  func applicationDidFinishLaunching(_ notification: Notification) {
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
          (1...2).contains(id.id)
        else { return OSStatus(eventNotHandledErr) }
        let desktop = id.id == 2
        MainActor.assumeIsolated {
          let owner = Unmanaged<QuickFind>.fromOpaque(context).takeUnretainedValue()
          if desktop { owner.toggleDesktop() } else { owner.toggle() }
        }
        return noErr
      }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    guard result == noErr else { return }
    registered =
      RegisterEventHotKey(
        UInt32(kVK_ANSI_F), UInt32(cmdKey | optionKey | controlKey),
        EventHotKeyID(signature: 0x5246_4C58, id: 1), GetApplicationEventTarget(), 0, &key) == noErr
    desktopRegistered =
      RegisterEventHotKey(
        UInt32(kVK_ANSI_K), UInt32(cmdKey | optionKey | controlKey),
        EventHotKeyID(signature: 0x5246_4C58, id: 2), GetApplicationEventTarget(), 0, &desktopKey)
      == noErr
  }

  func applicationWillTerminate(_ notification: Notification) {
    if let desktopKey { UnregisterEventHotKey(desktopKey) }
    if let key { UnregisterEventHotKey(key) }
    if let handler { RemoveEventHandler(handler) }
  }

  func toggleDesktop() {
    guard NSApp.modalWindow == nil else { return }
    if panel?.isKeyWindow == true {
      dismiss()
      return
    }
    desktop.toggle()
  }

  func toggle() {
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
        rootView: FinderView(finder: finder) { [weak self] in self?.dismiss() })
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
  }

  func dismiss() {
    finder.reset()
    panel?.orderOut(nil)
    previousApp?.activate()
    previousApp = nil
  }
}
