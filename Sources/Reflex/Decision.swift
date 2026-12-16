import Foundation
import ReflexCore
import Security

enum Provider: String, CaseIterable, Identifiable, Sendable {
  case rules = "Local rules"
  case ollama = "Ollama"
  case jev = "Jev"
  case openAI = "OpenAI"
  var id: Self { self }
  var hosted: Bool { self == .jev || self == .openAI }

}

protocol PersonalKey {
  var service: String { get }
}

extension Provider: PersonalKey {
  var service: String { "Reflex.\(rawValue)" }
}

extension PersonalKey {
  var keyQuery: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: "personal",
    ]
  }

  func save(_ secret: String) throws {
    let value = [kSecValueData as String: Data(secret.utf8)]
    let status = SecItemUpdate(keyQuery as CFDictionary, value as CFDictionary)
    if status == errSecItemNotFound {
      var item = keyQuery
      item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      item[kSecValueData as String] = Data(secret.utf8)
      guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw DecisionError.key }
    } else if status != errSecSuccess {
      throw DecisionError.key
    }
  }

  func removeKey() throws {
    let status = SecItemDelete(keyQuery as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw DecisionError.key }
  }

  func key() throws -> String {
    var query = keyQuery
    query[kSecReturnData as String] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
      let bytes = item as? Data, let secret = String(data: bytes, encoding: .utf8), !secret.isEmpty
    else { throw DecisionError.key }
    return secret
  }
}

enum DecisionError: LocalizedError {
  case key, malformed
  case http(Int)
  var errorDescription: String? {
    switch self {
    case .key: "Check your personal key in Keychain."
    case .malformed: "Missing or malformed decision."
    case .http(let code): "Provider returned HTTP \(code)."
    }
  }
}

final class RejectRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

struct Decision: Sendable {
  let intent: Intent?
  let usage: String
  static let choices = [
    "inbox": "Inbox", "review": "Review", "done": "Done",
    "clarify": "Unclear, conflicting, missing destination or no move requested",
  ]
  static let instruction =
    "Classify the requested destination only. inbox means incoming or backlog. review means ready to check. done means completed or finished. A correction such as Actually, Inbox overrides the prior request. Choose clarify if the destination is unspecified, multiple alternatives remain or there is no move request. Ticket identity is checked separately."

  static func run(
    _ provider: Provider, text: String, previous: Int?, model: String, testKey: String? = nil
  ) async throws -> Self {
    let state = "Command: \(text)"
    let endpoint: String
    let body: [String: Any]
    switch provider {
    case .rules:
      return Self(intent: Intent.parse(text, previous: previous), usage: "0 API calls")
    case .ollama:
      endpoint = "http://127.0.0.1:11434/api/chat"
      body = [
        "model": model, "stream": false, "think": false, "options": ["temperature": 0],
        "messages": [
          ["role": "system", "content": instruction + " Return a single JSON string."],
          ["role": "user", "content": state],
        ],
        "format": ["type": "string", "enum": choices.keys.sorted()],
      ]
    case .jev:
      endpoint = "https://api.typesafe.ai/v1/systemone"
      body = [
        "model": "jev-latest", "state": state,
        "questions": [
          "lane": ["type": "choice", "criteria": choices, "instructions": instruction]
        ],
      ]
    case .openAI:
      endpoint = "https://api.openai.com/v1/decisions"
      let options = choices.keys.sorted().map { ["value": $0, "description": choices[$0]!] }
      body = [
        "model": "gpt-6-luna", "input": state,
        "questions": [
          ["name": "lane", "type": "choice", "choices": options, "instructions": instruction]
        ],
      ]
    }
    var request = URLRequest(url: URL(string: endpoint)!, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if provider.hosted {
      let secret = try testKey ?? provider.key()
      request.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization")
    }
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let session = URLSession(
      configuration: .ephemeral, delegate: RejectRedirects(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw DecisionError.malformed }
    guard http.statusCode == 200 else { throw DecisionError.http(http.statusCode) }
    return try decode(data, provider: provider, text: text, previous: previous)
  }

  static func decode(_ data: Data, provider: Provider, text: String, previous: Int?) throws -> Self
  {
    typealias Object = [String: Any]
    guard let json = try? JSONSerialization.jsonObject(with: data) as? Object else {
      throw DecisionError.malformed
    }
    let choice: String?
    var tokens = (json["usage"] as? Object)?["input_tokens"] as? Int
    if provider == .ollama {
      guard let content = (json["message"] as? Object)?["content"] as? String,
        let result = try? JSONDecoder().decode(String.self, from: Data(content.utf8))
      else { throw DecisionError.malformed }
      choice = result
      tokens = json["prompt_eval_count"] as? Int
    } else if provider == .jev {
      choice = (json["answers"] as? [String: Object])?["lane"]?["choice"] as? String
    } else {
      let answers = json["answers"] as? [Object]
      guard answers?.count == 1 else { throw DecisionError.malformed }
      choice = answers?.first?["choice"] as? String
    }
    guard let choice, let lane = choices[choice] else { throw DecisionError.malformed }
    let intent =
      choice == "clarify"
      ? nil
      : ticket(text, previous: previous).flatMap {
        Intent.parse("move \($0) to \(lane)", previous: nil)
      }
    return Self(intent: intent, usage: tokens.map { "\($0) input tokens" } ?? "Usage unknown")
  }

  static func ticket(_ text: String, previous: Int?) -> Int? {
    let lower = text.lowercased()
    guard !lower.contains(/\b(or|either)\b/) else { return nil }
    let ids = text.matches(of: /[0-9]+/)
    if ids.isEmpty && lower.contains(/^actually\b/) { return previous }
    guard ids.count == 1, let id = Int(ids[0].output), (1...999999).contains(id) else { return nil }
    return id
  }
}
