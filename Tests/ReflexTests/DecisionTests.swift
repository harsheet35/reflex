import XCTest

@testable import Reflex

final class DecisionTests: XCTestCase {
  func testRejectedResponses() throws {
    for value in ["{}", "not JSON", #"{"answers":{"lane":{"choice":"delete"}}}"#] {
      XCTAssertThrowsError(
        try Decision.decode(
          Data(value.utf8), provider: .jev, text: "Move #42 to Review", previous: nil))
    }
    let bytes = Data(#"{"answers":{"lane":{"choice":"done"}}}"#.utf8)
    for input in ["Move it to Done", "Move 42 and 71 to Done"] {
      XCTAssertNil(try Decision.decode(bytes, provider: .jev, text: input, previous: nil).intent)
    }
  }

  func testProviderFixtures() async throws {
    let env = ProcessInfo.processInfo.environment
    let names = env["REFLEX_PROVIDERS"]?.split(separator: ",") ?? []
    try XCTSkipUnless(!names.isEmpty)
    let cases: [(String, Int?, String?)] = [
      ("Move #42 to Review", nil, "Review"),
      ("Mark ticket 42 as finished", nil, "Done"),
      ("Actually, Done", 42, "Done"),
      ("Move #42 somewhere", nil, nil),
      ("Move #42 to Review or Done", nil, nil),
      ("Move it to Review", nil, nil),
    ]
    for name in names {
      let provider = try XCTUnwrap(Provider(rawValue: String(name)))
      let key = env[provider == .jev ? "TYPESAFE_API_KEY" : "OPENAI_API_KEY"]
      if provider.hosted && key == nil {
        XCTFail("Missing test key")
        continue
      }
      for (i, item) in cases.enumerated() {
        let start = Date()
        do {
          let result = try await Decision.run(
            provider, text: item.0, previous: item.1,
            model: env["REFLEX_MODEL"] ?? "abliterant/qwen3.5-rana:9b", testKey: key)
          let lane = result.intent?.destination.rawValue
          print(
            "\(provider.rawValue) fixture \(i) \(lane ?? "clarify") \(Int(-start.timeIntervalSinceNow * 1000)) ms \(result.usage)"
          )
          XCTAssertEqual(lane, item.2)
          if item.2 != nil { XCTAssertEqual(result.intent?.id, 42) }
        } catch { XCTFail("\(provider.rawValue) fixture \(i) \(error.localizedDescription)") }
      }
    }
  }
}
