import AppKit
import MundartCore
import MundartEngine
import UniformTypeIdentifiers

/// The menu bar item, and the steps from key press to inserted text.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum State: Equatable {
        case loading, ready, recording, transcribing
        case problem(Message)
    }

    private let settings = Settings()
    private let recorder = Recorder()
    private let paster = Paster()
    private lazy var keys = KeyWatcher(key: settings.holdKey)
    private lazy var setup = SetupWindow(steps: [
        .init(title: .microphoneTitle, why: .microphoneWhy, button: .allow,
              isDone: { Permissions.microphone }, action: Permissions.askForMicrophone),
        .init(title: .keyboardTitle, why: .keyboardWhy, button: .allow,
              isDone: { Permissions.keyboard }, action: Permissions.askForKeyboard),
        .init(title: .modelTitle, why: .modelWhy, button: .choose,
              isDone: { [weak self] in self?.transcriber != nil }, action: { [weak self] in self?.chooseModel() }),
    ])

    private var statusItem: NSStatusItem!
    private var transcriber: Transcriber?
    private var lastText: String?
    private var timeLimit: Timer?
    private var state = State.loading { didSet { showState() } }

    // MARK: Start and end

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        showState()

        try? FileManager.default.createDirectory(at: Settings.modelFolder, withIntermediateDirectories: true)
        keys.onAction = { [weak self] in self?.handle($0) }
        loadModel()

        // macOS does not tell apps when a permission changes, so look once a second.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermissions() }
        }
        RunLoop.main.add(timer, forMode: .common)
        checkPermissions()

        if !Permissions.microphone || !Permissions.keyboard || modelURL == nil { setup.show(settings.language) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        recorder.cancel()
        paster.finish()
        // whisper.cpp's Metal part expects the model to be freed before the app exits.
        transcriber = nil
    }

    private func checkPermissions() {
        if Permissions.keyboard { keys.start() } else { keys.stop() }
        setup.refresh()
        // Clear a permission warning as soon as it no longer applies.
        if state == .problem(.noKeyboardAccess), Permissions.keyboard { settle() }
        if state == .problem(.noMicrophone), Permissions.microphone { settle() }
        if state == .ready, !Permissions.keyboard { state = .problem(.noKeyboardAccess) }
    }

    // MARK: Model

    private var modelURL: URL? { ModelFile.locate(chosen: settings.chosenModel, folder: Settings.modelFolder) }

    private func loadModel() {
        transcriber = nil
        guard let url = modelURL else {
            state = .problem(.noModel)
            return
        }
        state = .loading
        Task {
            // Loading takes seconds, so keep it off the main thread.
            let loaded = await Task.detached { try? Transcriber(model: url) }.value
            transcriber = loaded
            settle()
            if loaded == nil { state = .problem(.badModel) }
        }
    }

    /// The resting state: ready, or what is missing.
    private func settle() {
        if transcriber == nil {
            state = .problem(.noModel)
        } else {
            state = Permissions.keyboard ? .ready : .problem(.noKeyboardAccess)
        }
    }

    // MARK: Dictation

    private func handle(_ action: HoldKeyTracker.Action) {
        switch action {
        case .start: startRecording()
        case .stop: finishRecording()
        case .cancel:
            guard state == .recording else { return }
            endTimeLimit()
            recorder.cancel()
            settle()
        }
    }

    private func startRecording() {
        guard transcriber != nil, state != .recording, state != .transcribing else { return }
        guard Permissions.microphone else {
            state = .problem(.noMicrophone)
            setup.show(settings.language)
            return
        }
        do {
            try recorder.start()
            state = .recording
            let timer = Timer(timeInterval: Recorder.maximumSeconds, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.finishRecording() }
            }
            RunLoop.main.add(timer, forMode: .common)
            timeLimit = timer
        } catch {
            state = .problem(.recordingFailed)
        }
    }

    private func finishRecording() {
        guard state == .recording, let transcriber else { return }
        endTimeLimit()
        state = .transcribing
        Task {
            // Sound arrives in chunks, and people let go of the key on their last syllable.
            try? await Task.sleep(for: .milliseconds(200))
            let samples = recorder.stop()
            do {
                let words = settings.words
                if let text = try await transcriber.transcribe(samples, words: words) {
                    lastText = text
                    paster.insert(settings.addSpace ? text + " " : text)
                    settle()
                } else {
                    state = .problem(.nothingHeard)
                }
            } catch {
                state = .problem(.transcriptionFailed)
            }
        }
    }

    private func endTimeLimit() {
        timeLimit?.invalidate()
        timeLimit = nil
    }

    // MARK: Menu

    private func say(_ message: Message) -> String { message.text(settings.language) }

    private var stateMessage: Message {
        switch state {
        case .loading: .loading
        case .ready: .ready
        case .recording: .recording
        case .transcribing: .transcribing
        case .problem(let message): message
        }
    }

    private func showState() {
        let symbol = switch state {
        case .loading, .transcribing: "ellipsis.circle"
        case .ready, .problem(.nothingHeard): "mic"
        case .recording: "mic.fill"
        case .problem: "exclamationmark.triangle"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: say(stateMessage))
        image?.isTemplate = true
        statusItem?.button?.image = image
        statusItem?.button?.contentTintColor = state == .recording ? .systemRed : nil
        statusItem?.button?.toolTip = say(stateMessage)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: say(stateMessage), action: nil, keyEquivalent: "")
        if lastText != nil { add(.copyLast, #selector(copyLast), to: menu) }
        menu.addItem(.separator())

        let keyMenu = NSMenu()
        for key in HoldKey.allCases {
            let item = add(key.message, #selector(pickKey), to: keyMenu)
            item.representedObject = key.rawValue
            item.state = key == settings.holdKey ? .on : .off
        }
        addSubmenu(keyMenu, .holdKey, to: menu)

        let languageMenu = NSMenu()
        for (language, name) in [(AppLanguage.german, "Deutsch"), (.english, "English")] {
            let item = NSMenuItem(title: name, action: #selector(pickLanguage), keyEquivalent: "")
            item.target = self
            item.representedObject = language.rawValue
            item.state = language == settings.language ? .on : .off
            languageMenu.addItem(item)
        }
        addSubmenu(languageMenu, .language, to: menu)

        add(.addSpace, #selector(toggleSpace), to: menu).state = settings.addSpace ? .on : .off
        add(.editWords, #selector(editWords), to: menu)
        add(.chooseModel, #selector(chooseModel), to: menu)
        add(.showSetup, #selector(showSetup), to: menu)
        menu.addItem(.separator())
        add(.quit, #selector(quit), to: menu)
    }

    @discardableResult
    private func add(_ title: Message, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: say(title), action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    private func addSubmenu(_ submenu: NSMenu, _ title: Message, to menu: NSMenu) {
        let item = NSMenuItem(title: say(title), action: nil, keyEquivalent: "")
        item.submenu = submenu
        menu.addItem(item)
    }

    @objc private func copyLast() {
        guard let lastText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lastText, forType: .string)
    }

    @objc private func pickKey(_ sender: NSMenuItem) {
        guard let key = (sender.representedObject as? String).flatMap(HoldKey.init) else { return }
        settings.holdKey = key
        keys.change(to: key)
    }

    @objc private func pickLanguage(_ sender: NSMenuItem) {
        guard let language = (sender.representedObject as? String).flatMap(AppLanguage.init) else { return }
        settings.language = language
        showState()
    }

    @objc private func toggleSpace() { settings.addSpace.toggle() }

    @objc private func editWords() {
        let file = Settings.wordFile
        if !FileManager.default.fileExists(atPath: file.path) {
            try? say(.wordListHelp).write(to: file, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(file)
    }

    @objc private func chooseModel() {
        guard state != .recording, state != .transcribing, state != .loading else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bin") ?? .data]
        panel.directoryURL = Settings.modelFolder
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard ModelFile.isValid(url) else {
            state = .problem(.badModel)
            return
        }
        settings.chosenModel = url
        loadModel()
    }

    @objc private func showSetup() { setup.show(settings.language) }

    @objc private func quit() { NSApp.terminate(nil) }
}
