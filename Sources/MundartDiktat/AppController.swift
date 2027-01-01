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

    private struct Download {
        let model: CatalogModel
        let task: Task<Void, Never>
        var percent = 0
    }

    private let settings = Settings()
    private let recorder = Recorder()
    private let paster = Paster()
    private lazy var keys = KeyWatcher(key: settings.holdKey)
    private lazy var setup = SetupWindow(steps: [
        .init(title: .microphoneTitle, why: .microphoneWhy, button: Message.allow.text,
              isDone: { Permissions.microphone }, action: Permissions.askForMicrophone),
        .init(title: .keyboardTitle, why: .keyboardWhy, button: Message.allow.text,
              isDone: { Permissions.keyboard }, action: Permissions.askForKeyboard),
        .init(title: .modelTitle, why: .modelWhy, button: { [weak self] in self?.setupButton($0) ?? "" },
              isDone: { [weak self] in self?.transcriber != nil || self?.loading != nil },
              action: { [weak self] in self?.setupModel() }),
    ], ready: { [weak self] in self.map { $0.settings.holdKey.readyHint($0.settings.language) } ?? "" })

    private var statusItem: NSStatusItem!
    private var transcriber: Transcriber?
    private var activeModel: URL? // the loaded model, or the one being loaded
    private var loading: Task<Void, Never>?
    private var transcribing: Task<Void, Never>?
    private var download: Download?
    private var modelItems: [NSMenuItem] = []
    private var afterDictation: [() -> Void] = []
    private var wantsToSpeak = false // the key went down while the last text was still being written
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
        ModelDownloader.removeLeftovers(for: Settings.modelFolder)
        keys.onAction = { [weak self] in self?.handle($0) }
        recorder.onInterrupted = { [weak self] in self?.finishRecording() }
        loadModel()

        // macOS does not tell apps when a permission changes, so look once a second.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermissions() }
        }
        RunLoop.main.add(timer, forMode: .common)
        checkPermissions()

        if !Permissions.microphone || !Permissions.keyboard || modelURL == nil { setup.show(settings.language) }
    }

    /// whisper.cpp crashes if the app exits while it loads a model or transcribes, so let that finish first.
    /// The same goes for a paste, or the other app would get the old clipboard content.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard download != nil || loading != nil || transcribing != nil || paster.isPasting else { return .terminateNow }
        download?.task.cancel()
        afterDictation = []
        Task {
            while let busy = download?.task ?? loading ?? transcribing { await busy.value }
            while paster.isPasting { try? await Task.sleep(for: .milliseconds(50)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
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

    /// Call this through `whenIdle`: a running dictation needs its model until the end.
    private func loadModel() {
        let previous = loading
        previous?.cancel()
        loading = nil
        transcriber = nil
        activeModel = modelURL
        guard let url = activeModel else {
            state = .problem(.noModel)
            return
        }
        state = .loading
        loading = Task {
            // Never keep two models in memory. A cancelled load was replaced by a newer one.
            await previous?.value
            guard !Task.isCancelled else { return }
            // Loading takes seconds, so keep it off the main thread.
            let loaded = await Task.detached { try? Transcriber(model: url) }.value
            guard !Task.isCancelled else { return }
            loading = nil
            transcriber = loaded
            settle()
            if loaded == nil {
                activeModel = nil
                state = .problem(.badModel)
            }
        }
    }

    private func use(_ url: URL) {
        settings.chosenModel = url
        whenIdle { self.loadModel() }
    }

    /// Cancels, switches or downloads, depending on what the model's menu entry shows.
    private func pick(_ model: CatalogModel) {
        switch modelState(model) {
        case .inUse: settings.chosenModel = file(of: model) // another model may be waiting for the dictation to end
        case .downloading: download?.task.cancel()
        case .ready: use(file(of: model))
        case .missing: startDownload(model)
        }
    }

    private func startDownload(_ model: CatalogModel) {
        guard download == nil else { return }
        if state == .problem(.downloadFailed) { settle() }
        let task = Task {
            do {
                let file = try await ModelDownloader.download(
                    model, from: ModelCatalog.downloadBase, to: Settings.modelFolder
                ) { percent in
                    Task { @MainActor in
                        self.download?.percent = percent
                        self.showModels()
                    }
                }
                try Task.checkCancellation()
                use(file)
            } catch {
                if !Task.isCancelled { whenIdle { self.state = .problem(.downloadFailed) } }
            }
            download = nil
            showModels()
        }
        download = Download(model: model, task: task)
        showModels()
    }

    private func file(of model: CatalogModel) -> URL { Settings.modelFolder.appendingPathComponent(model.fileName) }

    private func modelState(_ model: CatalogModel) -> ModelState {
        ModelState(isInUse: activeModel?.path == file(of: model).path, isReady: model.isReady(in: Settings.modelFolder),
                   percent: download?.model == model ? download?.percent : nil)
    }

    /// Also runs while the menu is open, so that the percentage moves.
    private func showModels() {
        for (item, model) in zip(modelItems, ModelCatalog.all) {
            let modelState = modelState(model)
            item.title = modelState.title(of: model, settings.language)
            item.state = modelState == .inUse ? .on : .off
            // One download at a time. An item without an action is grey.
            item.action = modelState == .missing && download != nil ? nil : #selector(pickModel)
        }
        setup.refresh()
    }

    private func setupButton(_ language: AppLanguage) -> String {
        if let download { return "\(Message.cancel.text(language)) (\(download.percent) %)" }
        if state == .problem(.downloadFailed) { return Message.tryAgain.text(language) }
        return "\(Message.download.text(language)) (\(ModelCatalog.turbo.sizeText))"
    }

    private func setupModel() {
        if let download { download.task.cancel() } else { pick(ModelCatalog.turbo) }
    }

    /// The resting state: ready, or what is missing.
    private func settle() {
        if loading != nil {
            state = .loading
        } else if transcriber == nil {
            state = .problem(.noModel)
        } else {
            state = Permissions.keyboard ? .ready : .problem(.noKeyboardAccess)
        }
    }

    // MARK: Dictation

    private func handle(_ action: HoldKeyTracker.Action) {
        switch action {
        case .start: startRecording()
        case .stop:
            wantsToSpeak = false
            finishRecording()
        case .cancel:
            wantsToSpeak = false
            guard state == .recording else { return }
            endTimeLimit()
            recorder.cancel()
            endDictation()
        }
    }

    private var isDictating: Bool { state == .recording || state == .transcribing }

    /// Runs `work` now, or right after the running dictation.
    private func whenIdle(_ work: @escaping () -> Void) {
        if isDictating { afterDictation.append(work) } else { work() }
    }

    private func endDictation(_ problem: Message? = nil) {
        if let problem { state = .problem(problem) } else { settle() }
        let waiting = afterDictation
        afterDictation = []
        waiting.forEach { $0() }
        if wantsToSpeak {
            wantsToSpeak = false
            startRecording()
        }
    }

    private func startRecording() {
        if state == .transcribing { wantsToSpeak = true }
        guard transcriber != nil, !isDictating else { return }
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
        guard state == .recording else { return }
        endTimeLimit()
        state = .transcribing
        let target = NSWorkspace.shared.frontmostApplication?.processIdentifier
        transcribing = Task {
            defer { transcribing = nil }
            // Sound arrives in chunks, and people let go of the key on their last syllable.
            try? await Task.sleep(for: .milliseconds(200))
            let samples = recorder.stop()
            do {
                let words = settings.words
                if let text = try await transcriber?.transcribe(samples, words: words) {
                    lastText = text
                    // Private words must not land in a chat that came to the front in the meantime.
                    if NSWorkspace.shared.frontmostApplication?.processIdentifier == target {
                        paster.insert(settings.addSpace ? text + " " : text)
                        endDictation()
                    } else {
                        endDictation(.otherApp) // the menu still offers the text
                    }
                } else {
                    endDictation(.nothingHeard)
                }
            } catch {
                endDictation(.transcriptionFailed)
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

        let modelMenu = NSMenu()
        modelItems = ModelCatalog.all.enumerated().map { index, model in
            let item = add(model.name, #selector(pickModel), to: modelMenu)
            item.tag = index
            return item
        }
        modelMenu.addItem(.separator())
        let isOther = activeModel.map { active in !ModelCatalog.all.contains { file(of: $0).path == active.path } } ?? false
        add(.otherFile, #selector(chooseFile), to: modelMenu).state = isOther ? .on : .off
        addSubmenu(modelMenu, .modelTitle, to: menu)
        showModels()

        add(.addSpace, #selector(toggleSpace), to: menu).state = settings.addSpace ? .on : .off
        add(.editWords, #selector(editWords), to: menu)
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
        NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)
        NSPasteboard.general.setString(lastText, forType: .string)
    }

    @objc private func pickKey(_ sender: NSMenuItem) {
        guard let key = (sender.representedObject as? String).flatMap(HoldKey.init) else { return }
        settings.holdKey = key
        keys.change(to: key)
        setup.refresh()
    }

    @objc private func pickLanguage(_ sender: NSMenuItem) {
        guard let language = (sender.representedObject as? String).flatMap(AppLanguage.init) else { return }
        settings.language = language
        showState()
        setup.refresh()
    }

    @objc private func toggleSpace() { settings.addSpace.toggle() }

    @objc private func editWords() {
        let file = Settings.wordFile
        if !FileManager.default.fileExists(atPath: file.path) {
            try? say(.wordListHelp).write(to: file, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(file)
    }

    @objc private func pickModel(_ sender: NSMenuItem) { pick(ModelCatalog.all[sender.tag]) }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bin") ?? .data]
        panel.directoryURL = Settings.modelFolder
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard ModelFile.isValid(url) else {
            whenIdle { self.state = .problem(.badModel) }
            return
        }
        use(url)
    }

    @objc private func showSetup() { setup.show(settings.language) }

    @objc private func quit() { NSApp.terminate(nil) }
}
