import AppKit
import MundartCore

/// Inserts text at the cursor by pasting it, then puts the old clipboard content back.
@MainActor
final class Paster {
    /// Marks the key press this app sends, so that it does not count as the user typing.
    nonisolated static let eventMark: Int64 = 0x6d756e64

    private let swap = ClipboardSwap(board: SystemClipboard())
    private var restore: DispatchWorkItem?

    func insert(_ text: String) {
        restore?.cancel()
        swap.place(text)
        pressCommandV()

        // The other app reads the clipboard a moment after the key press, and nothing tells us when.
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.finish() } }
        restore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    /// The other app may still need the text on the clipboard.
    var isPasting: Bool { restore != nil }

    /// Gives the clipboard back at once, for example before the app quits.
    func finish() {
        guard restore != nil else { return }
        restore?.cancel()
        restore = nil
        swap.restore()
    }

    private func pressCommandV() {
        let source = CGEventSource(stateID: .privateState)
        let v: CGKeyCode = 9
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: v, keyDown: isDown)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: Self.eventMark)
            event?.post(tap: .cghidEventTap)
        }
    }
}

final class SystemClipboard: Clipboard {
    private static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    private static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    private let board = NSPasteboard.general

    var changeCount: Int { board.changeCount }

    func read() -> [NSPasteboardItem] {
        let items = board.pasteboardItems ?? []
        // Password managers clear what they copied after a while. They would not recognise a restored copy.
        guard !items.contains(where: { $0.types.contains(Self.transient) || $0.types.contains(Self.concealed) })
        else { return [] }
        // Items cannot be written back themselves, so copy their data.
        return items.map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    func write(_ content: [NSPasteboardItem]) {
        board.clearContents()
        if !content.isEmpty { board.writeObjects(content) }
    }

    func writeText(_ text: String) {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Asks clipboard managers not to keep dictated text. See nspasteboard.org.
        item.setString("", forType: Self.transient)
        item.setString("", forType: Self.concealed)
        board.prepareForNewContents(with: .currentHostOnly) // not to the iPhone over Universal Clipboard
        board.writeObjects([item])
    }
}
