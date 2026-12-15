import SwiftUI

struct ProviderSettings: View {
  @ObservedObject var board: BoardController
  @State private var secret = ""
  @State private var message = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Decision provider").font(.headline)
      Text(
        "Hosted providers receive your typed command or final transcript and the lane definitions. Audio and board contents stay on this Mac."
      )
      Picker("Provider", selection: $board.provider) {
        ForEach(Provider.allCases) { Text($0.rawValue).tag($0) }
      }.onChange(of: board.provider) {
        secret = ""
        message = ""
      }
      if board.provider.hosted {
        SecureField("Personal API key", text: $secret)
        Button("Save in Keychain") {
          defer { secret = "" }
          do {
            try board.provider.save(secret)
            message = "Saved for \(board.provider.rawValue)."
          } catch { message = error.localizedDescription }
        }.disabled(secret.isEmpty)
        Text(message)
      } else if board.provider == .ollama {
        TextField("Installed model", text: $board.model)
        Text("Local server · 127.0.0.1:11434")
      }
      if !board.attempts.isEmpty {
        Divider()
        Text("Recent model calls").font(.headline)
        ScrollView {
          VStack(alignment: .leading) {
            ForEach(board.attempts.indices, id: \.self) {
              Text(board.attempts[$0]).font(.caption.monospaced())
            }
          }
        }.frame(maxHeight: 130)
      }
    }.padding(20).frame(width: 440)
  }
}
