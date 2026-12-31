/// The parts of the system clipboard that pasting needs.
public protocol Clipboard: AnyObject {
    associatedtype Content
    /// Goes up each time any app writes to the clipboard.
    var changeCount: Int { get }
    func read() -> Content
    func write(_ content: Content)
    func writeText(_ text: String)
}

/// Puts text on the clipboard for pasting and gives the old content back afterwards.
public final class ClipboardSwap<Board: Clipboard> {
    private let board: Board
    private var saved: Board.Content?
    private var ownChangeCount: Int?

    public init(board: Board) { self.board = board }

    public func place(_ text: String) {
        // A second paste before the first restore must not save our own text as the old content.
        if saved == nil || board.changeCount != ownChangeCount {
            saved = board.read()
        }
        board.writeText(text)
        ownChangeCount = board.changeCount
    }

    /// Does nothing if the user or another app copied something in the meantime.
    public func restore() {
        defer {
            saved = nil
            ownChangeCount = nil
        }
        guard let saved, board.changeCount == ownChangeCount else { return }
        board.write(saved)
    }
}
