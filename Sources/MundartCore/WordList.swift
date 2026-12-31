import Foundation

/// The user's own names and terms, one per line. Lines starting with # are comments.
public struct WordList: Equatable, Sendable {
    public let words: [String]

    public init(text: String) {
        var seen = Set<String>()
        words = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && seen.insert($0).inserted }
    }

    /// Whisper reads at most about 224 tokens of prompt and drops the start of a longer one.
    /// Staying well below that keeps the words at the top of the list.
    public static let maxPromptLength = 500

    /// A hint for Whisper, or nil when the list is empty.
    public var prompt: String? {
        let start = "Namen und Begriffe: "
        var body = ""
        for word in words {
            let next = body.isEmpty ? word : body + ", " + word
            if start.count + next.count + 1 > Self.maxPromptLength { break }
            body = next
        }
        return body.isEmpty ? nil : start + body + "."
    }
}
