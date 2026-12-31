import Foundation
import MundartCore
import MundartEngine

// Transcribes recordings with a model, to compare models and measure speed.

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(1)
}

var arguments = Array(CommandLine.arguments.dropFirst())

func option(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name) else { return nil }
    guard index + 1 < arguments.count else { fail("\(name) needs a value") }
    let value = arguments[index + 1]
    arguments.removeSubrange(index...index + 1)
    return value
}

let modelPath = option("--model")
let wordsPath = option("--words")
let beamText = option("--beam") ?? "5"

guard let modelPath, let beam = Int(beamText), (1...8).contains(beam), !arguments.isEmpty else {
    fail("""
    Usage: mundart-cli --model model.bin [--words words.txt] [--beam 1-8] recording.wav ...
    Recordings must be 16 kHz mono 16-bit WAV. To convert one:
      ffmpeg -i input.m4a -ar 16000 -ac 1 -c:a pcm_s16le output.wav
    """)
}

func seconds(_ duration: Duration) -> String {
    let parts = duration.components
    return String(format: "%.2f s", Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
}

do {
    let words = WordList(text: try wordsPath.map { try String(contentsOfFile: $0, encoding: .utf8) } ?? "")
    let clock = ContinuousClock()

    let loadStart = clock.now
    let transcriber = try Transcriber(model: URL(fileURLWithPath: modelPath))
    print("model loaded in \(seconds(clock.now - loadStart))")

    for path in arguments {
        let samples = try WAVFile.samples(from: Data(contentsOf: URL(fileURLWithPath: path)))
        let start = clock.now
        let text = try await transcriber.transcribe(samples, words: words, beamSize: beam)
        let length = String(format: "%.1f", Double(samples.count) / Double(SpeechGate.sampleRate))
        print("\(path) (\(length) s, took \(seconds(clock.now - start)))")
        print("  \(text ?? "[no speech]")")
    }
} catch {
    fail("Failed: \(error)")
}
