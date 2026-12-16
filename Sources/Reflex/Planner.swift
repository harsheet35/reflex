import Foundation
import FreefallCore

enum Planner: String, CaseIterable, PersonalKey {
  case ollama, lmstudio, vllm, openai, anthropic, gemini, openrouter, deepseek, vercel
  var name: String {
    switch self {
    case .ollama: "Ollama"
    case .lmstudio: "LM Studio"
    case .vllm: "vLLM"
    case .openai: "OpenAI"
    case .anthropic: "Anthropic"
    case .gemini: "Gemini"
    case .openrouter: "OpenRouter"
    case .deepseek: "DeepSeek"
    case .vercel: "Vercel AI Gateway"
    }
  }
  var hosted: Bool { ![.ollama, .lmstudio, .vllm].contains(self) }
  var service: String { "Reflex.Studio." + rawValue }
  var modelKey: String { service + ".model" }
  var savedModel: String {
    UserDefaults.standard.string(forKey: modelKey)
      ?? (self == .ollama ? UserDefaults.standard.string(forKey: "agentLocalModel") ?? CommandRouter.model : "")
  }
}

struct PlannerRequest: Equatable {
  let provider: Planner
  let model: String
  let instruction: String
  let mode: InputMode
  let bundle: String

  var navigation: Bool {
    guard let steps = NavigationSteps.parse(instruction) else { return false }
    return steps.allSatisfy { NavigationSteps.actions.contains($0.lowercased()) }
  }

  var hosted: Bool { provider.hosted && !navigation }
  var spec: String {
    navigation ? "ollama:" + CommandRouter.model : provider.rawValue + ":" + model
  }
  var ready: Bool {
    navigation || (!model.isEmpty && model.count <= 160 &&
      model.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil &&
      (hosted || !model.lowercased().contains("cloud")))
  }
  var rateKey: String { provider.service + ".rates." + model }
  var rates: [String] { UserDefaults.standard.stringArray(forKey: rateKey) ?? ["", ""] }

  func receipt(_ note: String?) -> String {
    if navigation { return "Local shortcut · No model calls" }
    let unknown = provider.name + " · Usage unknown"
    guard let note, note.hasPrefix("reflex-usage "),
      let usage = note.split(separator: " ").last,
      let values = try? JSONDecoder().decode([Int].self, from: Data(usage.utf8)),
      values.count == 3, values.allSatisfy({ $0 >= 0 }) else { return unknown }
    if values[0] == 0 { return "Local shortcut · No model calls" }
    let tokens = "\(values[1]) in · \(values[2]) out"
    if !hosted { return provider.name + " · " + tokens }
    guard let input = rates.first.flatMap(Double.init), let output = rates.last.flatMap(Double.init),
      input.isFinite, output.isFinite, input >= 0, output >= 0 else { return tokens + " · Cost unknown" }
    let usd = (Double(values[1]) * input + Double(values[2]) * output) / 1_000_000
    return tokens + String(format: " · Est. $%.6f", usd)
  }
}
