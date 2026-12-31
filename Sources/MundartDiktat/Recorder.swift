import AVFoundation
import MundartCore

/// Records the microphone into memory as 16 kHz mono. Nothing is written to disk.
final class Recorder {
    enum Problem: Error { case noInput }

    /// Stops a recording nobody ends, for example if the key release was missed.
    static let maximumSeconds = 300.0

    private var engine: AVAudioEngine?
    private var collector: Collector?

    func start() throws {
        cancel()
        // A new engine each time follows the current input device, for example after connecting a headset.
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let collector = Collector(from: format)
        else { throw Problem.noInput }

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            collector.add(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine
        self.collector = collector
    }

    func stop() -> [Float] {
        let collector = self.collector
        cancel()
        return collector?.finish() ?? []
    }

    func cancel() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        collector = nil
    }
}

/// Converts and keeps the sound. The audio system calls `add` from its own thread.
private final class Collector: @unchecked Sendable {
    private let lock = NSLock()
    private let converter: AVAudioConverter
    private let output: AVAudioFormat
    private var samples: [Float] = []

    init?(from input: AVAudioFormat) {
        guard let output = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Double(SpeechGate.sampleRate), channels: 1, interleaved: false),
            let converter = AVAudioConverter(from: input, to: output)
        else { return nil }
        self.output = output
        self.converter = converter
    }

    func add(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { convert(buffer) }
    }

    /// Returns everything recorded, including what the converter still holds back.
    func finish() -> [Float] {
        lock.withLock {
            convert(nil)
            return samples
        }
    }

    private func convert(_ buffer: AVAudioPCMBuffer?) {
        let ratio = output.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer?.frameLength ?? 4096) * ratio) + 1024
        guard let converted = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: capacity) else { return }
        nonisolated(unsafe) var pending = buffer // the converter calls the block before it returns
        converter.convert(to: converted, error: nil) { _, status in
            if let next = pending {
                pending = nil
                status.pointee = .haveData
                return next
            }
            status.pointee = buffer == nil ? .endOfStream : .noDataNow
            return nil
        }
        if let channel = converted.floatChannelData?[0] {
            samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(converted.frameLength)))
        }
    }
}
