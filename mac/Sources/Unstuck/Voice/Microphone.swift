import AVFoundation

/// The microphone, open only between start and stop. Hands out 16 kHz mono 16-bit audio.
/// All engine work happens on one queue, so the bar never waits for it.
final class Microphone: @unchecked Sendable {
  private let queue = DispatchQueue(label: "com.kamalesh.unstuck.microphone", qos: .userInteractive)
  private var engine: AVAudioEngine? // Only touched on `queue`.

  func start(onAudio: @escaping @Sendable (Data, Float) -> Void, onFailure: @escaping @Sendable () -> Void) {
    queue.async { [self] in
      shut()
      let engine = AVAudioEngine()
      let input = engine.inputNode
      let from = input.outputFormat(forBus: 0)
      guard from.sampleRate > 0,
            let to = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true),
            let converter = AVAudioConverter(from: from, to: to) else { return onFailure() }
      input.installTap(onBus: 0, bufferSize: 2048, format: from) { @Sendable buffer, _ in
        let size = AVAudioFrameCount(Double(buffer.frameLength) * 16_000 / from.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: size) else { return }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
        converter.convert(to: out, error: nil) { _, status in
          status.pointee = pending == nil ? .noDataNow : .haveData
          defer { pending = nil }
          return pending
        }
        guard out.frameLength > 0, let samples = out.int16ChannelData?[0] else { return }
        let n = Int(out.frameLength)
        onAudio(Data(bytes: samples, count: n * 2), Microphone.level(UnsafeBufferPointer(start: samples, count: n)))
      }
      do { try engine.start() } catch { return onFailure() }
      self.engine = engine
    }
  }

  /// Closes the microphone. Queued at once, so a start that follows is not undone by it.
  func close() {
    queue.async { [self] in shut() }
  }

  /// Like close, but returns after the last audio has been handed out.
  func stop() async {
    await withCheckedContinuation { done in
      queue.async { [self] in
        shut()
        done.resume()
      }
    }
  }

  private func shut() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  /// 0 to 1, how loud the voice is.
  static func level(_ samples: UnsafeBufferPointer<Int16>) -> Float {
    guard !samples.isEmpty else { return 0 }
    let sum = samples.reduce(Float(0)) { $0 + pow(Float($1) / 32768, 2) }
    return min(1, (sum / Float(samples.count)).squareRoot() * 6)
  }
}
