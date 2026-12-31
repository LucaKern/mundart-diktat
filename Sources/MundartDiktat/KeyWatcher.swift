import AppKit
import MundartCore

/// Watches the keyboard for the key being held. It never looks at which character was typed.
@MainActor
final class KeyWatcher {
    var onAction: ((HoldKeyTracker.Action) -> Void)?

    private var tracker: HoldKeyTracker
    private var monitors: [Any] = []

    init(key: HoldKey) { tracker = HoldKeyTracker(key: key) }

    /// Needs accessibility access, so call this once it has been granted.
    func start() {
        guard monitors.isEmpty else { return }
        let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let everywhere = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) {
            monitors.append(everywhere)
        }
        // The first monitor does not see events that go to this app's own windows.
        if let own = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) {
            monitors.append(own)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let action = tracker.change(to: tracker.key) { onAction?(action) }
    }

    func change(to key: HoldKey) {
        if let action = tracker.change(to: key) { onAction?(action) }
    }

    private func handle(_ event: NSEvent) {
        let action = event.type == .flagsChanged
            ? tracker.modifiersChanged(keyCode: event.keyCode, flags: UInt64(event.modifierFlags.rawValue))
            : tracker.otherKeyPressed()
        if let action { onAction?(action) }
    }
}
