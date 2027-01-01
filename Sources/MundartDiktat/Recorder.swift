import AVFoundation
import MundartCore

/// Records the microphone into memory as 16 kHz mono. Nothing is written to disk.
final class Recorder {
    enum Problem: Error { case noInput }

    /// Stops a recording nobody ends, for example if the key release was missed.
    static let maximumSeconds = 300.0

    /// Called when the microphone is gone and could not be replaced. What was said before is kept for `stop`.
    var onInterrupted: (() -> Void)?

    private var engine: AVAudioEngine?
    private var collector: Collector?
    private var observer: NSObjectProtocol?
    private var earlier: [Float] = []
    private var restarts = 0

    func start() throws {
        cancel()
        try listen()
    }

    private func listen() throws {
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
        // The engine stops by itself when the input changes. Headsets often do that as soon as they record.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self, weak engine] _ in
            // Leave the handler first: stopping and freeing the engine inside it can hang the app.
            DispatchQueue.main.async {
                guard let self, let engine, engine === self.engine else { return }
                self.restart()
            }
        }
    }

    private func restart() {
        guard let collector else { return }
        earlier += collector.finish()
        release()
        restarts += 1
        do {
            guard restarts <= 5 else { throw Problem.noInput }
            try listen()
        } catch {
            onInterrupted?()
        }
    }

    func stop() -> [Float] {
        let collector = self.collector
        release()
        let samples = earlier + (collector?.finish() ?? [])
        cancel()
        return samples
    }

    func cancel() {
        release()
        earlier = []
        restarts = 0
    }

    private func release() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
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
    private let mono: AVAudioFormat
    private let output: AVAudioFormat
    private var samples: [Float] = []

    init?(from input: AVAudioFormat) {
        guard let output = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Double(SpeechGate.sampleRate), channels: 1, interleaved: false),
            let mono = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: input.sampleRate, channels: 1, interleaved: false),
            let converter = AVAudioConverter(from: mono, to: output)
        else { return nil }
        self.mono = mono
        self.output = output
        self.converter = converter
    }

    func add(_ buffer: AVAudioPCMBuffer) {
        guard let mixed = mix(buffer) else { return }
        lock.withLock { convert(mixed) }
    }

    /// Adds up all channels. The converter would only take the first, but audio interfaces
    /// often have the microphone on another one. The gain keeps the noise of many channels at the level of one.
    private func mix(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard let source = buffer.floatChannelData,
              let mixed = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength),
              let target = mixed.floatChannelData?[0]
        else { return nil }
        mixed.frameLength = buffer.frameLength
        let gain = 1 / Float(buffer.format.channelCount).squareRoot()
        for frame in 0..<Int(buffer.frameLength) {
            target[frame] = 0
            for channel in 0..<Int(buffer.format.channelCount) {
                target[frame] += source[channel][frame * buffer.stride]
            }
            target[frame] *= gain
        }
        return mixed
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
