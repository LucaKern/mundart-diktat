import Foundation
import Testing
@testable import MundartCore

struct TextCleanerTests {
    @Test func usesSwissSpelling() {
        #expect(TextCleaner.clean(" Die Straße ist groß. ") == "Die Strasse ist gross.")
        #expect(TextCleaner.swissSpelling("STRAẞE") == "STRASSE")
    }

    @Test func joinsLines() {
        #expect(TextCleaner.clean(" Guten Tag.\n Wie geht es?") == "Guten Tag. Wie geht es?")
    }

    @Test(arguments: ["", "  \n", "...", "[Musik]", "(Applaus)", "*Lachen*",
                      "Untertitel der Amara.org-Community", " Untertitelung des ZDF, 2020 ",
                      "Untertitel im Auftrag des ZDF für funk, 2017"])
    func dropsInventedText(raw: String) {
        #expect(TextCleaner.clean(raw) == nil)
    }

    @Test(arguments: ["Die Untertitel der Amara.org-Community sind gut.", "(Ja) oder (nein)",
                      "Wir treffen uns 2027", "Vielen Dank."])
    func keepsRealText(raw: String) {
        #expect(TextCleaner.clean(raw) == raw)
    }
}

struct WordListTests {
    @Test func readsOneWordPerLine() {
        let list = WordList(text: "# Kommentar\nKöniz\n\n  Bümpliz \r\nKöniz\n")
        #expect(list.words == ["Köniz", "Bümpliz"])
        #expect(list.prompt == "Namen und Begriffe: Köniz, Bümpliz.")
    }

    @Test func emptyListHasNoPrompt() {
        #expect(WordList(text: "# nur Kommentar\n").prompt == nil)
    }

    @Test func longListKeepsTheTopWords() throws {
        let words = (1...500).map { "Wort\($0)" }
        let prompt = try #require(WordList(text: words.joined(separator: "\n")).prompt)
        #expect(prompt.count <= WordList.maxPromptLength)
        #expect(prompt.contains("Wort1, Wort2,"))
        #expect(!prompt.contains("Wort500"))
    }
}

struct SpeechGateTests {
    private func tone(seconds: Double, level: Float) -> [Float] {
        (0..<Int(seconds * 16_000)).map { level * Float(sin(Double($0) * 0.1)) }
    }

    @Test func acceptsSpeechLevels() {
        #expect(SpeechGate.speech(in: tone(seconds: 1, level: 0.1)) != nil)
        #expect(SpeechGate.speech(in: [Float](repeating: 0, count: 32_000) + tone(seconds: 0.3, level: 0.05)) != nil)
    }

    @Test func rejectsSilenceNoiseAndTaps() {
        #expect(SpeechGate.speech(in: []) == nil)
        #expect(SpeechGate.speech(in: [Float](repeating: 0, count: 48_000)) == nil)
        #expect(SpeechGate.speech(in: tone(seconds: 3, level: 0.002)) == nil)
        #expect(SpeechGate.speech(in: tone(seconds: 0.2, level: 0.5)) == nil)
        let click = [Float](repeating: 0, count: 16_000) + tone(seconds: 0.04, level: 0.8) + [Float](repeating: 0, count: 16_000)
        #expect(SpeechGate.speech(in: click) == nil)
    }

    @Test func cutsSilenceBeforeAndAfter() throws {
        let silence = [Float](repeating: 0, count: 60 * 16_000)
        let range = try #require(SpeechGate.speech(in: silence + tone(seconds: 3, level: 0.1) + silence))
        #expect(range.count < 4 * 16_000)
        #expect(range.contains(60 * 16_000) && range.contains(63 * 16_000 - 1))
    }

    @Test func shortensLongPauses() throws {
        let first = tone(seconds: 1, level: 0.1)
        let second = tone(seconds: 1.5, level: 0.2)
        let trimmed = try #require(SpeechGate.trimmed(first + [Float](repeating: 0, count: 5 * 16_000) + second))
        #expect(trimmed.count == first.count + 9_600 + second.count)
        #expect(Array(trimmed.prefix(first.count)) == first)
        #expect(Array(trimmed.suffix(second.count)) == second)
    }

    @Test func keepsShortPauses() {
        let speech = tone(seconds: 1, level: 0.1)
        let recording = speech + [Float](repeating: 0, count: 16_000) + speech
        #expect(SpeechGate.trimmed(recording) == recording)
        #expect(SpeechGate.trimmed([Float](repeating: 0, count: 48_000)) == nil)
    }

    @Test func shortensEveryLongPause() throws {
        let speech = tone(seconds: 1, level: 0.1)
        let pauses = [3, 1, 10].map { [Float](repeating: 0, count: $0 * 16_000) }
        let recording = speech + pauses[0] + speech + pauses[1] + speech + pauses[2] + speech
        let trimmed = try #require(SpeechGate.trimmed(recording))
        #expect(trimmed.count == 4 * speech.count + 9_600 + 16_000 + 9_600)
        #expect(Array(trimmed.suffix(speech.count)) == speech)
    }
}

struct HoldKeyTests {
    private let option = HoldKey.rightOption

    @Test func holdAndRelease() {
        var tracker = HoldKeyTracker(key: option)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: option.flag) == .start)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: option.flag) == nil)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: 0) == .stop)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: 0) == nil)
    }

    @Test func releaseIsSeenWhileTheLeftKeyIsStillDown() {
        var tracker = HoldKeyTracker(key: option)
        _ = tracker.modifiersChanged(keyCode: 61, flags: 0x80000 | 0x20 | 0x40)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: 0x80000 | 0x20) == .stop)
    }

    @Test func anotherKeyCancelsOnce() {
        var tracker = HoldKeyTracker(key: option)
        _ = tracker.modifiersChanged(keyCode: 61, flags: option.flag)
        #expect(tracker.otherKeyPressed() == .cancel)
        #expect(tracker.otherKeyPressed() == nil)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: 0) == nil)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: option.flag) == .start)
    }

    @Test func anotherModifierCancels() {
        var tracker = HoldKeyTracker(key: option)
        _ = tracker.modifiersChanged(keyCode: 61, flags: option.flag)
        #expect(tracker.modifiersChanged(keyCode: 56, flags: option.flag | 0x2) == .cancel)
    }

    @Test func typingWithoutHoldingDoesNothing() {
        var tracker = HoldKeyTracker(key: option)
        #expect(tracker.otherKeyPressed() == nil)
        #expect(tracker.modifiersChanged(keyCode: 58, flags: 0x20) == nil)
    }

    @Test func aMissedReleaseCancels() {
        var tracker = HoldKeyTracker(key: option)
        _ = tracker.modifiersChanged(keyCode: 61, flags: option.flag)
        #expect(tracker.looked(isDown: true) == nil)
        #expect(tracker.looked(isDown: false) == nil)
        #expect(tracker.looked(isDown: false) == .cancel)
        #expect(tracker.looked(isDown: false) == nil)
        #expect(tracker.modifiersChanged(keyCode: 61, flags: option.flag) == .start)
    }

    @Test func aKeyThatNeverLooksPressedIsNotCancelled() {
        var tracker = HoldKeyTracker(key: option)
        _ = tracker.modifiersChanged(keyCode: 61, flags: option.flag)
        for _ in 0..<5 { #expect(tracker.looked(isDown: false) == nil) }
        #expect(tracker.modifiersChanged(keyCode: 61, flags: 0) == .stop)
    }

    @Test func changingTheKeyCancels() {
        var tracker = HoldKeyTracker(key: option)
        _ = tracker.modifiersChanged(keyCode: 61, flags: option.flag)
        #expect(tracker.change(to: .function) == .cancel)
        #expect(tracker.modifiersChanged(keyCode: 63, flags: HoldKey.function.flag) == .start)
    }
}

private final class FakeClipboard: Clipboard {
    private(set) var changeCount = 0
    private(set) var content: String
    init(_ content: String) { self.content = content }
    func read() -> String { content }
    func write(_ content: String) { self.content = content; changeCount += 1 }
    func writeText(_ text: String) { write(text) }
}

struct ClipboardSwapTests {
    @Test func givesTheOldContentBack() {
        let board = FakeClipboard("alt")
        let swap = ClipboardSwap(board: board)
        swap.place("Diktat")
        #expect(board.content == "Diktat")
        swap.restore()
        #expect(board.content == "alt")
    }

    @Test func keepsWhatTheUserCopiedMeanwhile() {
        let board = FakeClipboard("alt")
        let swap = ClipboardSwap(board: board)
        swap.place("Diktat")
        board.write("neu kopiert")
        swap.restore()
        #expect(board.content == "neu kopiert")
    }

    @Test func twoQuickPastesStillRestoreTheOriginal() {
        let board = FakeClipboard("alt")
        let swap = ClipboardSwap(board: board)
        swap.place("eins")
        swap.place("zwei")
        swap.restore()
        #expect(board.content == "alt")
    }

    @Test func copyBetweenTwoPastesIsKept() {
        let board = FakeClipboard("alt")
        let swap = ClipboardSwap(board: board)
        swap.place("eins")
        board.write("neu kopiert")
        swap.place("zwei")
        swap.restore()
        #expect(board.content == "neu kopiert")
    }

    @Test func restoreTwiceDoesNothing() {
        let board = FakeClipboard("alt")
        let swap = ClipboardSwap(board: board)
        swap.place("Diktat")
        swap.restore()
        board.write("später")
        swap.restore()
        #expect(board.content == "später")
    }
}

struct ModelFileTests {
    @Test func findsAUsableModel() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(ModelFile.locate(chosen: nil, folder: folder) == nil)

        let broken = folder.appendingPathComponent("a.bin")
        let good = folder.appendingPathComponent("b.bin")
        try Data("<html>".utf8).write(to: broken)
        try Data([0x6c, 0x6d, 0x67, 0x67, 1, 2]).write(to: good)
        #expect(ModelFile.locate(chosen: nil, folder: folder)?.lastPathComponent == "b.bin")
        #expect(ModelFile.locate(chosen: broken, folder: folder)?.lastPathComponent == "b.bin")
        #expect(ModelFile.locate(chosen: folder.appendingPathComponent("gone.bin"), folder: folder)?.lastPathComponent == "b.bin")
    }
}

struct ModelCatalogTests {
    private let model = CatalogModel(name: .turboName, fileName: "m.bin", size: 6, sha256: "")

    @Test func everyEntryIsComplete() {
        for model in ModelCatalog.all {
            #expect(model.size > 0 && model.fileName.hasSuffix(".bin"))
            #expect(model.sha256.count == 64 && model.sha256.allSatisfy { "0123456789abcdef".contains($0) })
        }
        #expect(Set(ModelCatalog.all.map(\.fileName)).count == ModelCatalog.all.count)
    }

    @Test func readyNeedsTheRightSizeAndFormat() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(model.fileName)
        #expect(!model.isReady(in: folder))
        try Data("<html>".utf8).write(to: file)
        #expect(!model.isReady(in: folder))
        try Data([0x6c, 0x6d, 0x67, 0x67, 1]).write(to: file)
        #expect(!model.isReady(in: folder))
        try Data([0x6c, 0x6d, 0x67, 0x67, 1, 2]).write(to: file)
        #expect(model.isReady(in: folder))
    }

    @Test func picksTheState() {
        func state(inUse: Bool = false, ready: Bool = false, percent: Int? = nil) -> ModelState {
            ModelState(isInUse: inUse, isReady: ready, percent: percent)
        }
        #expect(state() == .missing)
        #expect(state(percent: 0) == .downloading(percent: 0))
        #expect(state(ready: true) == .ready)
        #expect(state(inUse: true, ready: true) == .inUse)
    }

    @Test func titlesShowTheState() {
        let turbo = ModelCatalog.turbo
        #expect(ModelState.inUse.title(of: turbo, .german) == "gcoli Turbo (schnell)")
        #expect(ModelState.ready.title(of: turbo, .english) == "gcoli Turbo (fast) – ready on this Mac")
        #expect(ModelState.missing.title(of: turbo, .german) == "gcoli Turbo (schnell) – Herunterladen, 874 MB")
        #expect(ModelState.missing.title(of: ModelCatalog.gschribe, .english).hasSuffix("Download, 1.7 GB"))
        #expect(ModelState.downloading(percent: 42).title(of: turbo, .german) == "gcoli Turbo (schnell) – 42 %, klicken zum Abbrechen")
    }
}

struct WAVFileTests {
    private func wav(rate: UInt32 = 16_000, extraChunk: Bool = false, samples: [Int16]) -> Data {
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        var data = Data("RIFF".utf8) + bytes(UInt32(0)) + Data("WAVEfmt ".utf8) + bytes(UInt32(16))
        data += bytes(UInt16(1)) + bytes(UInt16(1)) + bytes(rate) + bytes(rate * 2) + bytes(UInt16(2)) + bytes(UInt16(16))
        if extraChunk { data += Data("LIST".utf8) + bytes(UInt32(3)) + Data([1, 2, 3, 0]) }
        data += Data("data".utf8) + bytes(UInt32(samples.count * 2))
        for sample in samples { data += bytes(sample) }
        return data
    }

    @Test func readsSamples() throws {
        #expect(try WAVFile.samples(from: wav(samples: [0, 16384, -32768])) == [0, 0.5, -1])
        #expect(try WAVFile.samples(from: wav(extraChunk: true, samples: [16384])) == [0.5])
    }

    @Test func refusesOtherFormats() {
        #expect(throws: WAVFile.Problem.notWAV) { try WAVFile.samples(from: Data("nope".utf8)) }
        #expect(throws: WAVFile.Problem.unsupportedFormat) { try WAVFile.samples(from: wav(rate: 44_100, samples: [1])) }
    }
}

struct LanguageTests {
    @Test func picksTheLanguage() {
        #expect(AppLanguage.preferred(from: ["de-CH", "en"]) == .german)
        #expect(AppLanguage.preferred(from: ["gsw-CH"]) == .german)
        #expect(AppLanguage.preferred(from: ["fr-CH", "de-CH"]) == .english)
        #expect(AppLanguage.preferred(from: []) == .english)
    }

    @Test func readyHintNamesTheChosenKeyInBothLanguages() {
        #expect(HoldKey.rightOption.readyHint(.german) == "Bereit. Halte die rechte Optionstaste ⌥ und rede.")
        #expect(HoldKey.rightOption.readyHint(.english) == "Ready. Hold Right Option ⌥ and speak.")
        #expect(HoldKey.function.readyHint(.english) == "Ready. Hold the fn key and speak.")
        for language in AppLanguage.allCases {
            let hints = HoldKey.allCases.map { $0.readyHint(language) }
            #expect(Set(hints).count == HoldKey.allCases.count)
            #expect(hints.allSatisfy { !$0.contains("ß") })
        }
    }

    @Test func noTextIsEmptyOrUsesSharpS() {
        for message in Message.allCases {
            #expect(!message.text(.german).isEmpty && !message.text(.english).isEmpty)
            #expect(!message.text(.german).contains("ß"))
        }
    }
}
