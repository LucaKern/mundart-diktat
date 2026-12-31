/// Decides whether a recording is worth transcribing.
/// Whisper invents text when it gets silence, so silence must never reach it.
public enum SpeechGate {
    public static let sampleRate = 16_000

    static let minimumSeconds = 0.3
    /// About -46 dBFS. Quiet rooms are usually below this, close speech well above.
    static let loudness: Float = 0.005
    static let frameSeconds = 0.02
    static let minimumLoudFrames = 8

    public static func containsSpeech(_ samples: [Float]) -> Bool {
        guard samples.count >= Int(minimumSeconds * Double(sampleRate)) else { return false }
        let size = Int(frameSeconds * Double(sampleRate))
        var loudFrames = 0
        var start = 0
        while start + size <= samples.count {
            var energy: Float = 0
            for sample in samples[start..<start + size] { energy += sample * sample }
            if (energy / Float(size)).squareRoot() >= loudness {
                loudFrames += 1
                if loudFrames >= minimumLoudFrames { return true }
            }
            start += size
        }
        return false
    }
}
