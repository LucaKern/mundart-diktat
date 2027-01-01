/// Decides whether a recording is worth transcribing.
/// Whisper invents text when it gets silence, so silence must never reach it.
public enum SpeechGate {
    public static let sampleRate = 16_000

    static let minimumSeconds = 0.3
    /// About -46 dBFS. Quiet rooms are usually below this, close speech well above.
    static let loudness: Float = 0.005
    static let frameSeconds = 0.02
    static let minimumLoudFrames = 8
    /// Kept before and after the speech, for soft beginnings and endings.
    static let marginSeconds = 0.3

    /// The part from the first to the last sound, or nil if there is no speech.
    public static func speech(in samples: [Float]) -> Range<Int>? {
        guard samples.count >= Int(minimumSeconds * Double(sampleRate)) else { return nil }
        let size = Int(frameSeconds * Double(sampleRate))
        var loudFrames = 0
        var first = 0
        var last = 0
        var start = 0
        while start + size <= samples.count {
            var energy: Float = 0
            for sample in samples[start..<start + size] { energy += sample * sample }
            if (energy / Float(size)).squareRoot() >= loudness {
                if loudFrames == 0 { first = start }
                last = start + size
                loudFrames += 1
            }
            start += size
        }
        guard loudFrames >= minimumLoudFrames else { return nil }
        let margin = Int(marginSeconds * Double(sampleRate))
        return max(0, first - margin)..<min(samples.count, last + margin)
    }
}
