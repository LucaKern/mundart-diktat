import AppKit

@main
@MainActor
enum App {
    // NSApplication does not keep its delegate alive.
    private static let controller = AppController()

    static func main() {
        let app = NSApplication.shared
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
