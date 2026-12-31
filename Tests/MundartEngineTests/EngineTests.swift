import Foundation
import MundartCore
import Testing
@testable import MundartEngine

/// Uses the tiny test model that comes with whisper.cpp's source. It has no real weights,
/// so this checks loading and calling, not recognition.
struct EngineTests {
    private static let testModel = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/whisper.cpp/models/for-tests-ggml-tiny.bin")

    @Test func refusesAFileThatIsNoModel() {
        #expect(throws: Transcriber.Problem.cannotLoadModel) {
            _ = try Transcriber(model: URL(fileURLWithPath: #filePath))
        }
    }

    @Test func silenceNeverReachesTheModel() async throws {
        let transcriber = try Transcriber(model: Self.testModel)
        let text = try await transcriber.transcribe([Float](repeating: 0, count: 32_000), words: WordList(text: ""))
        #expect(text == nil)
    }
}
