import AVFoundation
import Speech
import SwiftUI

@MainActor
final class Voice: ObservableObject {
  @Published private(set) var active = false
  @Published private(set) var feedback = ""
  private var generation = UUID()
  private var engine: AVAudioEngine?
  private var finish: (() -> Void)?
  private var timeout: Task<Void, Never>?
  private var recognition: Task<Void, Never>?

  func cancel() {
    generation = UUID()
    release()
    recognition?.cancel()
    active = false
    feedback = ""
  }

  func release() {
    timeout?.cancel()
    timeout = nil
    if let engine {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      self.engine = nil
    }
    finish?()
    finish = nil
  }

  @available(macOS 26, *)
  func begin(live: Bool = false, final: @escaping (String) -> Void) {
    guard !active else { return }
    cancel()
    let token = generation
    active = true
    feedback = "Starting microphone…"
    let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
    finish = { input.finish() }
    recognition = Task {
      defer {
        if generation == token {
          release()
          active = false
        }
      }
      guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else {
        feedback = "Launch the app with scripts/run.sh to enable voice."
        return
      }
      let granted = await AVCaptureDevice.requestAccess(for: .audio)
      guard token == generation else { return }
      guard granted else {
        feedback = "Allow microphone access in System Settings."
        return
      }
      do {
        let transcriber = Self.transcriber()
        guard
          let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        else {
          feedback = "On-device English transcription unavailable."
          return
        }
        guard token == generation, finish != nil else {
          if token == generation { feedback = "Hold again to speak." }
          return
        }
        let audio = AVAudioEngine()
        let node = audio.inputNode
        let source = node.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0,
          let converter = AVAudioConverter(from: source, to: format)
        else {
          feedback = "No compatible microphone."
          return
        }
        node.installTap(
          onBus: 0, bufferSize: 2048, format: source, block: Self.tap(converter, input))
        engine = audio
        try audio.start()
        feedback = "Listening on device…"
        timeout = Task {
          try? await Task.sleep(for: .seconds(live ? 60 : 20))
          guard !Task.isCancelled, token == generation else { return }
          cancel()
          feedback =
            live
            ? "Listening ended after one minute."
            : "Recording stopped after 20 seconds. Try a shorter command."
        }
        let transcript = try await Self.transcribe(
          transcriber, stream,
          segment: { chunk, isFinal in
            guard live, self.generation == token else { return }
            self.feedback = chunk
            if isFinal || Guide.normalized(chunk) == "stop" { final(chunk) }
          }
        ) { partial in
          if !live && self.generation == token { self.feedback = partial }
        }
        guard token == generation else { return }
        if live {
          feedback = ""
          return
        }
        feedback = transcript.isEmpty ? "No speech detected." : transcript
        if !transcript.isEmpty { final(transcript) }
      } catch {
        if generation == token {
          feedback =
            "Could not transcribe locally. Check your microphone and English speech assets."
        }
      }
    }
  }

  @available(macOS 26, *)
  nonisolated static func tap(
    _ converter: AVAudioConverter, _ input: AsyncStream<AnalyzerInput>.Continuation
  ) -> AVAudioNodeTapBlock {
    { buffer, _ in
      let ratio = converter.outputFormat.sampleRate / buffer.format.sampleRate
      let count = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio)) + 64
      guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: count)
      else { return }
      // AVAudioConverter pulls synchronously within this tap callback.
      nonisolated(unsafe) let source = buffer
      nonisolated(unsafe) var supplied = false
      let status = converter.convert(to: output, error: nil) { _, flag in
        if supplied {
          flag.pointee = .noDataNow
          return nil
        }
        supplied = true
        flag.pointee = .haveData
        return source
      }
      if status != .error && output.frameLength > 0 { input.yield(AnalyzerInput(buffer: output)) }
    }
  }

  @available(macOS 26, *)
  static func transcriber() -> SpeechTranscriber {
    SpeechTranscriber(locale: Locale(identifier: "en_US"), preset: .progressiveTranscription)
  }

  @available(macOS 26, *)
  static func transcribe(
    _ module: SpeechTranscriber, _ stream: AsyncStream<AnalyzerInput>,
    segment: ((String, Bool) -> Void)? = nil,
    partial: @escaping (String) -> Void
  ) async throws -> String {
    let analyzer = SpeechAnalyzer(modules: [module])
    let reader = Task {
      var complete = ""
      for try await result in module.results {
        let chunk = String(result.text.characters)
        segment?(chunk, result.isFinal)
        partial(complete + chunk)
        if result.isFinal { complete += chunk }
      }
      return complete.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    do {
      try await analyzer.start(inputSequence: stream)
      try await analyzer.finalizeAndFinishThroughEndOfInput()
      return try await reader.value
    } catch {
      reader.cancel()
      await analyzer.cancelAndFinishNow()
      throw error
    }
  }
}
