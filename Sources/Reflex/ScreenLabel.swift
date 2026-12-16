import ScreenCaptureKit
import Vision

enum ScreenLabel {
  static func query(_ instruction: String) -> String? {
    guard let match = instruction.wholeMatch(of: /(?i)(?:locate|point to|show me) (.+)/) else { return nil }
    let label = match.1.trimmingCharacters(in: .whitespacesAndNewlines)
    return label.isEmpty ? nil : label
  }

  static func locate(_ label: String, in image: CGImage, bounds: CGRect) throws -> CGRect? {
    let read = VNRecognizeTextRequest()
    // Avoid Neural Engine compilation on the first lookup.
    for (stage, devices) in try read.supportedComputeStageDevices {
      if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
        read.setComputeDevice(cpu, for: stage)
      }
    }
    read.recognitionLevel = .accurate
    read.usesLanguageCorrection = false
    read.minimumTextHeight = 0.005
    try VNImageRequestHandler(cgImage: image).perform([read])
    let matches = (read.results ?? []).filter {
      guard let candidate = $0.topCandidates(1).first else { return false }
      return candidate.string.caseInsensitiveCompare(label) == .orderedSame
    }
    guard matches.count == 1, let match = matches.first,
      let best = match.topCandidates(1).first, best.confidence >= 0.65 else { return nil }
    let box = match.boundingBox
    return CGRect(x: bounds.minX + box.minX * bounds.width, y: bounds.minY + (1 - box.maxY) * bounds.height,
                  width: box.width * bounds.width, height: box.height * bounds.height)
  }

  static func scan(_ label: String, pid: pid_t) async throws -> CGRect? {
    func window() async throws -> SCWindow {
      let desktop = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
      let windows = desktop.windows.filter { $0.owningApplication?.processID == pid && $0.windowLayer == 0 }
      guard windows.count == 1, let first = windows.first else { throw ControlError.noWindow }
      return first
    }
    let source = try await window()
    let filter = SCContentFilter(desktopIndependentWindow: source)
    let options = SCStreamConfiguration()
    let scale = min(2, 2048 / max(source.frame.width, source.frame.height))
    options.width = Int(source.frame.width * scale)
    options.height = Int(source.frame.height * scale)
    options.showsCursor = false
    options.ignoreShadowsSingleWindow = true
    try Task.checkCancellation()
    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: options)
    let result = try locate(label, in: image, bounds: source.frame)
    let current = try await window()
    guard current.windowID == source.windowID, current.frame == source.frame else { throw ControlError.changed }
    return result
  }
}
