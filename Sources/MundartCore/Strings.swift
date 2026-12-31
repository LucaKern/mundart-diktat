public enum AppLanguage: String, CaseIterable, Sendable {
    case german = "de", english = "en"

    public static func preferred(from codes: [String]) -> AppLanguage {
        guard let first = codes.first else { return .english }
        return first.hasPrefix("de") || first.hasPrefix("gsw") ? .german : .english
    }
}

/// All text the app shows. A missing translation does not compile.
public enum Message: CaseIterable, Sendable {
    case ready, loading, recording, transcribing
    case noModel, badModel, noMicrophone, noKeyboardAccess, recordingFailed, transcriptionFailed, nothingHeard
    case holdKey, rightOption, rightCommand, rightControl, function
    case language, addSpace, editWords, chooseModel, showSetup, copyLast, quit
    case setupTitle, setupIntro, microphoneTitle, microphoneWhy, keyboardTitle, keyboardWhy
    case modelTitle, modelWhy, allow, choose, done, privacy
    case wordListHelp

    public func text(_ language: AppLanguage) -> String {
        let (german, english) = both
        return language == .german ? german : english
    }

    private var both: (String, String) {
        switch self {
        case .ready: ("Bereit", "Ready")
        case .loading: ("Sprachmodell wird geladen …", "Loading speech model …")
        case .recording: ("Aufnahme läuft …", "Recording …")
        case .transcribing: ("Text wird geschrieben …", "Writing text …")
        case .noModel: ("Kein Sprachmodell gefunden", "No speech model found")
        case .badModel: ("Das Sprachmodell lässt sich nicht laden", "The speech model could not be loaded")
        case .noMicrophone: ("Kein Zugriff auf das Mikrofon", "No access to the microphone")
        case .noKeyboardAccess: ("Bedienungshilfen sind nicht erlaubt", "Accessibility access is not allowed")
        case .recordingFailed: ("Die Aufnahme hat nicht geklappt", "Recording failed")
        case .transcriptionFailed: ("Die Erkennung hat nicht geklappt", "Transcription failed")
        case .nothingHeard: ("Nichts gehört", "Nothing heard")
        case .holdKey: ("Taste zum Halten", "Key to hold")
        case .rightOption: ("Rechte Optionstaste ⌥", "Right Option ⌥")
        case .rightCommand: ("Rechte Befehlstaste ⌘", "Right Command ⌘")
        case .rightControl: ("Rechte Controltaste ⌃", "Right Control ⌃")
        case .function: ("fn-Taste", "fn key")
        case .language: ("Sprache der App", "App language")
        case .addSpace: ("Leerzeichen nach dem Text", "Add a space after the text")
        case .editWords: ("Eigene Wörter bearbeiten …", "Edit your own words …")
        case .chooseModel: ("Sprachmodell wählen …", "Choose speech model …")
        case .showSetup: ("Einrichtung …", "Setup …")
        case .copyLast: ("Letzten Text kopieren", "Copy last text")
        case .quit: ("Mundart Diktat beenden", "Quit Mundart Diktat")
        case .setupTitle: ("Mundart Diktat einrichten", "Set up Mundart Diktat")
        case .setupIntro:
            ("Taste halten, Schweizerdeutsch reden, loslassen. Der hochdeutsche Text erscheint dort, wo dein Cursor steht.",
             "Hold the key, speak Swiss German, release. The High German text appears where your cursor is.")
        case .microphoneTitle: ("Mikrofon", "Microphone")
        case .microphoneWhy:
            ("Die App hört nur zu, solange du die Taste hältst.",
             "The app only listens while you hold the key.")
        case .keyboardTitle: ("Bedienungshilfen", "Accessibility")
        case .keyboardWhy:
            ("Damit die App die gehaltene Taste erkennt und den Text einfügen kann. Was du tippst, wird nicht gespeichert.",
             "So the app can notice the held key and insert the text. What you type is not stored.")
        case .modelTitle: ("Sprachmodell", "Speech model")
        case .modelWhy:
            ("Eine Datei, die mit .bin endet. Wie du sie bekommst, steht im README.",
             "A file ending in .bin. The README explains how to get it.")
        case .allow: ("Erlauben", "Allow")
        case .choose: ("Wählen …", "Choose …")
        case .done: ("Erledigt", "Done")
        case .privacy:
            ("Alles läuft auf diesem Mac. Aufnahmen werden nicht gespeichert.",
             "Everything runs on this Mac. Recordings are not saved.")
        case .wordListHelp:
            ("# Eigene Namen und Begriffe, einer pro Zeile. Das Wichtigste zuerst.\n# Speichern genügt, die App liest die Liste vor jedem Diktat.\n",
             "# Your own names and terms, one per line. Most important first.\n# Just save the file. The app reads it before each dictation.\n")
        }
    }
}

extension HoldKey {
    public var message: Message {
        switch self {
        case .rightOption: .rightOption
        case .rightCommand: .rightCommand
        case .rightControl: .rightControl
        case .function: .function
        }
    }
}
