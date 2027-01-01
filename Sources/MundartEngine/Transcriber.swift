import Foundation
import MundartCore
import WhisperShim

/// Loads a speech model and turns recordings into text. Calls run one after the other.
public actor Transcriber {
    public enum Problem: Error { case cannotLoadModel, transcriptionFailed }

    private let model: OpaquePointer

    public init(model url: URL) throws {
        guard ModelFile.isValid(url), let model = shim_open(url.path) else { throw Problem.cannotLoadModel }
        self.model = model
    }

    deinit { shim_close(model) }

    /// Returns nil when there is no speech in the recording.
    public func transcribe(_ samples: [Float], words: WordList, beamSize: Int = 5) throws -> String? {
        guard let speech = SpeechGate.speech(in: samples) else { return nil }
        let threads = max(1, min(8, ProcessInfo.processInfo.activeProcessorCount - 2))
        let result = samples[speech].withUnsafeBufferPointer { buffer in
            shim_transcribe(model, buffer.baseAddress, Int32(buffer.count), words.prompt, Int32(beamSize), Int32(threads))
        }
        guard let result else { throw Problem.transcriptionFailed }
        defer { free(result) }
        return TextCleaner.clean(String(cString: result))
    }
}
