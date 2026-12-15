import ApplicationServices
import Foundation

enum FinderViewMode: String, CaseIterable, Sendable {
  case icon, list, column, gallery

  var label: String { rawValue + " view" }

  init?(command: String) {
    let text = command.lowercased().trimmingCharacters(
      in: .whitespacesAndNewlines.union(.punctuationCharacters))
    for prefix in ["use ", "switch to ", "change to ", "actually, ", "actually ", ""]
    where text.hasPrefix(prefix) {
      let requested = text.dropFirst(prefix.count)
      if let mode = Self.allCases.first(where: { $0.label == requested }) {
        self = mode
        return
      }
    }
    return nil
  }
}

struct ViewChange: Equatable, Sendable {
  let id = UUID()
  let title: String
  let from: FinderViewMode
  let to: FinderViewMode
  let frame: CGRect
}

// Adapted from Freefall's AXNode.actions and perform in FreefallClient/AX.swift.
// MIT, copyright 2026 Freefall contributors. See ThirdParty/Freefall-LICENSE.txt.
extension AXUIElement {
  var supportsPress: Bool {
    var names: CFArray?
    guard AXUIElementCopyActionNames(self, &names) == .success,
      let actions = names as? [String]
    else { return false }
    return actions.contains(kAXPressAction)
  }

  func pressViewButton() -> AXError {
    AXUIElementPerformAction(self, kAXPressAction as CFString)
  }
}
