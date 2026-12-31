import Foundation

/// Reads 16 kHz mono 16-bit WAV files, for the command line tool.
public enum WAVFile {
    public enum Problem: Error, Equatable { case notWAV, unsupportedFormat }

    public static func samples(from data: Data) throws -> [Float] {
        let bytes = [UInt8](data)
        func number(_ at: Int, _ size: Int) -> Int {
            (0..<size).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
        }
        func tag(_ at: Int) -> String { String(decoding: bytes[at..<at + 4], as: UTF8.self) }

        guard bytes.count >= 12, tag(0) == "RIFF", tag(8) == "WAVE" else { throw Problem.notWAV }
        var position = 12
        var formatIsRight = false
        while position + 8 <= bytes.count {
            let name = tag(position)
            let start = position + 8
            let end = min(start + number(position + 4, 4), bytes.count)
            if name == "fmt ", end - start >= 16 {
                formatIsRight = number(start + 2, 2) == 1
                    && number(start + 4, 4) == SpeechGate.sampleRate
                    && number(start + 14, 2) == 16
            } else if name == "data" {
                guard formatIsRight else { throw Problem.unsupportedFormat }
                return stride(from: start, to: end - 1, by: 2).map {
                    Float(Int16(truncatingIfNeeded: number($0, 2))) / 32768
                }
            }
            position = end + (end - start) % 2
        }
        throw Problem.unsupportedFormat
    }
}
