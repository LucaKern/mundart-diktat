/// The key the user holds while speaking.
public enum HoldKey: String, CaseIterable, Sendable {
    case rightOption, rightCommand, rightControl, function

    /// macOS virtual key code.
    public var keyCode: UInt16 {
        switch self {
        case .rightOption: 61
        case .rightCommand: 54
        case .rightControl: 62
        case .function: 63
        }
    }

    /// The bit macOS sets in the event flags while this exact key is down.
    /// Left and right keys have separate bits.
    public var flag: UInt64 {
        switch self {
        case .rightOption: 0x40
        case .rightCommand: 0x10
        case .rightControl: 0x2000
        case .function: 0x80_0000
        }
    }
}

/// Follows keyboard events and reports when to start and stop.
/// Pressing any other key while holding means the user wants a normal shortcut
/// or a character such as @, so the recording is cancelled.
public struct HoldKeyTracker {
    public enum Action: Equatable, Sendable { case start, stop, cancel }

    public private(set) var key: HoldKey
    private var isHeld = false

    public init(key: HoldKey) { self.key = key }

    public mutating func modifiersChanged(keyCode: UInt16, flags: UInt64) -> Action? {
        guard keyCode == key.keyCode else { return cancelIfHeld() }
        let isDown = flags & key.flag != 0
        if isDown && !isHeld {
            isHeld = true
            return .start
        }
        if !isDown && isHeld {
            isHeld = false
            return .stop
        }
        return nil
    }

    public mutating func otherKeyPressed() -> Action? { cancelIfHeld() }

    /// Returns .cancel if the old key was being held.
    public mutating func change(to newKey: HoldKey) -> Action? {
        key = newKey
        return cancelIfHeld()
    }

    private mutating func cancelIfHeld() -> Action? {
        guard isHeld else { return nil }
        isHeld = false
        return .cancel
    }
}
