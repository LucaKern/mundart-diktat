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

    /// A quiet stretch inside the speech longer than this is shortened to the margin on each side.
    static let longPauseSeconds = 2.0

    /// The part from the first to the last sound, or nil if there is no speech.
    public static func speech(in samples: [Float]) -> Range<Int>? {
        guard let kept = parts(in: samples), let first = kept.first, let last = kept.last else { return nil }
        return first.lowerBound..<last.upperBound
    }

    /// The recording without the silence before and after the speech and with long pauses shortened,
    /// or nil if there is no speech. Short pauses stay as they are.
    public static func trimmed(_ samples: [Float]) -> [Float]? {
        guard let kept = parts(in: samples) else { return nil }
        return kept.flatMap { samples[$0] }
    }

    /// The stretches to keep, in order. A new one starts after every long pause.
    private static func parts(in samples: [Float]) -> [Range<Int>]? {
        guard samples.count >= Int(minimumSeconds * Double(sampleRate)) else { return nil }
        let size = Int(frameSeconds * Double(sampleRate))
        let margin = Int(marginSeconds * Double(sampleRate))
        let longPause = Int(longPauseSeconds * Double(sampleRate))
        var kept: [Range<Int>] = []
        var loudFrames = 0
        var first = 0
        var last = 0
        var start = 0
        while start + size <= samples.count {
            var energy: Float = 0
            for sample in samples[start..<start + size] { energy += sample * sample }
            if (energy / Float(size)).squareRoot() >= loudness {
                if loudFrames == 0 {
                    first = max(0, start - margin)
                } else if start - last > longPause {
                    kept.append(first..<last + margin)
                    first = start - margin
                }
                last = start + size
                loudFrames += 1
            }
            start += size
        }
        guard loudFrames >= minimumLoudFrames else { return nil }
        return kept + [first..<min(samples.count, last + margin)]
    }
}
