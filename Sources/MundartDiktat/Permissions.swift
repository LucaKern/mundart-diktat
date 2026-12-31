import AppKit
import AVFoundation

enum Permissions {
    static var microphone: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    static var keyboard: Bool { AXIsProcessTrusted() }

    /// Shows macOS's question the first time. After a no, only System Settings can change it.
    static func askForMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        } else {
            openSettings("Privacy_Microphone")
        }
    }

    static func askForKeyboard() {
        let prompt = "AXTrustedCheckOptionPrompt" // value of kAXTrustedCheckOptionPrompt
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        openSettings("Privacy_Accessibility")
    }

    private static func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
