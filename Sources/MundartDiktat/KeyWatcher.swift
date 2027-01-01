import AppKit
import MundartCore

/// Watches the keyboard for the key being held. It never looks at which character was typed.
@MainActor
final class KeyWatcher {
    var onAction: ((HoldKeyTracker.Action) -> Void)?

    private var tracker: HoldKeyTracker
    private var monitors: [Any] = []
    private var look: Timer?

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
        report(tracker.change(to: tracker.key))
    }

    func change(to key: HoldKey) {
        report(tracker.change(to: key))
    }

    private func handle(_ event: NSEvent) {
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == Paster.eventMark { return }
        let action = event.type == .flagsChanged
            ? tracker.modifiersChanged(keyCode: event.keyCode, flags: UInt64(event.modifierFlags.rawValue))
            : tracker.otherKeyPressed()
        report(action)
    }

    private func report(_ action: HoldKeyTracker.Action?) {
        guard let action else { return }
        look?.invalidate()
        look = nil
        if action == .start {
            let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.lookAtKey() }
            }
            RunLoop.main.add(timer, forMode: .common) // also while a menu is open
            look = timer
        }
        onAction?(action)
    }

    private func lookAtKey() {
        let isDown = tracker.key == .function
            ? CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn)
            : CGEventSource.keyState(.combinedSessionState, key: tracker.key.keyCode)
        report(tracker.looked(isDown: isDown))
    }
}
