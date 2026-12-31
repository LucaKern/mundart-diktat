import Foundation
import MundartCore

/// The user's choices, and where the app keeps its files.
struct Settings {
    private let defaults = UserDefaults.standard

    var holdKey: HoldKey {
        get { defaults.string(forKey: "holdKey").flatMap(HoldKey.init) ?? .rightOption }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "holdKey") }
    }

    var language: AppLanguage {
        get {
            defaults.string(forKey: "language").flatMap(AppLanguage.init)
                ?? .preferred(from: Locale.preferredLanguages)
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "language") }
    }

    var addSpace: Bool {
        get { defaults.object(forKey: "addSpace") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "addSpace") }
    }

    var chosenModel: URL? {
        get { defaults.string(forKey: "model").map { URL(fileURLWithPath: $0) } }
        nonmutating set { defaults.set(newValue?.path, forKey: "model") }
    }

    static let folder = URL.applicationSupportDirectory.appending(path: "Mundart Diktat")
    static let modelFolder = folder.appending(path: "models")
    static let wordFile = folder.appending(path: "words.txt")

    var words: WordList {
        WordList(text: (try? String(contentsOf: Self.wordFile, encoding: .utf8)) ?? "")
    }
}
