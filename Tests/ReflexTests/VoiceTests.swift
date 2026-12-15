import AVFoundation
import Speech
import XCTest

@testable import Reflex

final class VoiceTests: XCTestCase {
  @MainActor
  func testOnDeviceSpeech() async throws {
    guard #available(macOS 26, *),
      let path = ProcessInfo.processInfo.environment["REFLEX_SPEECH_FIXTURE"]
    else { throw XCTSkip("Needs macOS 26 and generated speech") }
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let module = Voice.transcriber()
    let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module])
    let converter = try XCTUnwrap(
      AVAudioConverter(from: file.processingFormat, to: try XCTUnwrap(format)))
    let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
    let tap = Voice.tap(converter, input)
    while file.framePosition < file.length {
      let buffer = try XCTUnwrap(
        AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2048))
      try file.read(into: buffer)
      tap(buffer, AVAudioTime(sampleTime: 0, atRate: file.processingFormat.sampleRate))
    }
    input.finish()
    var updates = 0
    let text = try await Voice.transcribe(module, stream) { _ in updates += 1 }
    print("Recognition updates: \(updates)")
    XCTAssertTrue(text.lowercased().contains("review"))
    XCTAssertTrue(text.contains("42"))
    let board = BoardController()
    for _ in 0..<250 where !board.ready { try await Task.sleep(for: .milliseconds(20)) }
    board.preview(text)
    for _ in 0..<250 where board.resolving { try await Task.sleep(for: .milliseconds(20)) }
    let move = try XCTUnwrap(board.session.pending)
    let ids = ProcessInfo.processInfo.environment["REFLEX_BATCH_SPEECH"] == "1" ? [42, 16] : [42]
    XCTAssertEqual(move.map(\.ticket.id), ids)
    XCTAssertEqual(move[0].ticket.id, 42)
    XCTAssertEqual(move[0].destination.rawValue, "Review")
    XCTAssertNil(board.session.inFlight)
    board.stop(clearTarget: false)
    XCTAssertNil(board.session.pending)
    board.preview("Actually, Done.")
    for _ in 0..<250 where board.resolving { try await Task.sleep(for: .milliseconds(20)) }
    XCTAssertEqual(board.session.pending?.first?.destination.rawValue, "Done")
  }
}
