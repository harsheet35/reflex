import Foundation

enum CommandRoute: Equatable {
  case desktop, files, workspaces, sandbox

  init?(_ text: String) {
    let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if DesktopCommand(input) != nil {
      self = .desktop
    } else if input.wholeMatch(of: /(?i)(find|reveal)\s+\S.*/) != nil {
      self = .files
    } else if input.wholeMatch(of: /(?i)(start|launch|replay)\s+\S.*/) != nil {
      self = .workspaces
    } else if input.wholeMatch(of: /(?i)move\s+#?\d+.*/) != nil {
      self = .sandbox
    } else {
      return nil
    }
  }
}

enum CommandRouter {
  static let model = "abliterant/qwen3.5-rana:9b"
  private struct Output: Decodable {
    let action: String
    let target: String
  }
  private static let verbs = [
    "switch": "Switch to", "highlight": "Highlight", "find": "Find", "start": "Start",
    "replay": "Replay",
  ]

  static func proposal(_ content: String, for text: String) throws -> String? {
    let output = try JSONDecoder().decode(Output.self, from: Data(content.utf8))
    guard let verb = verbs[output.action] else { return nil }
    let target = output.target.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !target.isEmpty, target.count <= 128, !target.contains(where: { $0.isNewline }),
      text.localizedCaseInsensitiveContains(target)
    else { return nil }
    return verb + " " + target
  }

  static func suggest(_ input: String) async throws -> String? {
    guard input.count <= 500,
      input.firstMatch(
        of: /(?i)\b(don't|don’t|not|never|cancel|stop|delete|send|erase|remove|quit|close)\b/)
        == nil
    else { return nil }
    let instructions = """
      Translate user language to a command, using these examples:
      "Take me to Notes" => {"action":"switch","target":"Notes"}
      "Help me locate the file budget.xlsx" => {"action":"find","target":"budget.xlsx"}
      "Where can I see the Share button?" => {"action":"highlight","target":"Share"}
      "Run my saved routine Writing" => {"action":"replay","target":"Writing"}
      "Change my desktop picture" => {"action":"clarify","target":""}
      Classify one user request. switch brings an already running app forward. highlight points to a visible control without clicking. find searches for a local filename. start starts a named workspace. replay reviews a saved routine. Copy only the target name verbatim from the request, omitting the article and surrounding words. For missing or ambiguous targets, multiple tasks, unsafe actions, or anything else use clarify and an empty target.
      """
    let body: [String: Any] = [
      "model": model, "stream": false, "think": false,
      "options": ["temperature": 0, "num_predict": 80],
      "messages": [
        ["role": "system", "content": instructions], ["role": "user", "content": input],
      ],
      "format": [
        "type": "object",
        "properties": [
          "action": ["type": "string", "enum": verbs.keys.sorted() + ["clarify"]],
          "target": ["type": "string"],
        ], "required": ["action", "target"],
      ],
    ]
    var request = URLRequest(
      url: URL(string: "http://127.0.0.1:11434/api/chat")!, timeoutInterval: 20)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let session = URLSession(
      configuration: .ephemeral, delegate: RejectRedirects(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      let result = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let content = (result["message"] as? [String: Any])?["content"] as? String
    else { throw DecisionError.malformed }
    return try proposal(content, for: input)
  }
}
