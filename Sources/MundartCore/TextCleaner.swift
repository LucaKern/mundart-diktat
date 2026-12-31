import Foundation

/// Turns Whisper's raw output into text that can be inserted.
public enum TextCleaner {
    /// Lines Whisper learned from subtitles and invents when it hears nothing useful.
    /// Only dropped when they are the whole result, so dictated text is never cut.
    private static let inventedLines = [
        "untertitel der amara.org-community",
        "untertitel von stephanie geiges",
        "untertitel im auftrag des zdf für funk",
        "untertitelung des zdf",
        "untertitel im auftrag des zdf",
    ]

    /// Returns nil when nothing useful is left.
    public static func clean(_ raw: String) -> String? {
        let text = raw
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        if isSoundLabel(text) { return nil }

        var bare = text.lowercased().trimmingCharacters(in: .punctuationCharacters)
        if let year = bare.range(of: #",? *20\d\d$"#, options: .regularExpression) {
            bare.removeSubrange(year)
        }
        if inventedLines.contains(bare) { return nil }

        return swissSpelling(text)
    }

    /// Swiss Standard German does not use ß.
    public static func swissSpelling(_ text: String) -> String {
        text.replacingOccurrences(of: "ß", with: "ss")
            .replacingOccurrences(of: "ẞ", with: "SS")
    }

    /// "[Musik]" or "(Applaus)" as the only output.
    private static func isSoundLabel(_ text: String) -> Bool {
        let pairs: [(Character, Character)] = [("[", "]"), ("(", ")"), ("*", "*")]
        return pairs.contains { open, close in
            text.count > 2 && text.first == open && text.last == close
                && !text.dropFirst().dropLast().contains(where: { $0 == open || $0 == close })
        }
    }
}
