import AppKit
import MundartCore

/// Explains the two permissions and the speech model, and shows what is still missing.
@MainActor
final class SetupWindow: NSObject {
    struct Step {
        let title: Message
        let why: Message
        let button: (AppLanguage) -> String
        let isDone: () -> Bool
        let action: () -> Void
    }

    private let steps: [Step]
    private var window: NSWindow?
    private var buttons: [NSButton] = []
    private var language = AppLanguage.english

    init(steps: [Step]) { self.steps = steps }

    func show(_ language: AppLanguage) {
        window?.close()
        self.language = language

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        stack.addArrangedSubview(label(.setupIntro, font: .systemFont(ofSize: 14)))

        buttons = steps.enumerated().map { index, step in
            let button = NSButton(title: "", target: self, action: #selector(pressed))
            button.tag = index
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 180).isActive = true

            let text = NSStackView(views: [
                label(step.title, font: .boldSystemFont(ofSize: 13)),
                label(step.why, font: .systemFont(ofSize: 12), color: .secondaryLabelColor),
            ])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 3

            let row = NSStackView(views: [text, button])
            row.spacing = 16
            row.alignment = .centerY
            stack.addArrangedSubview(row)
            return button
        }
        stack.addArrangedSubview(label(.privacy, font: .systemFont(ofSize: 12), color: .secondaryLabelColor))

        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = Message.setupTitle.text(language)
        window.isReleasedWhenClosed = false
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.center()
        self.window = window
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func refresh() {
        guard window != nil else { return }
        for (button, step) in zip(buttons, steps) {
            let done = step.isDone()
            button.isEnabled = !done
            button.title = done ? Message.done.text(language) : step.button(language)
        }
    }

    @objc private func pressed(_ sender: NSButton) { steps[sender.tag].action() }

    private func label(_ message: Message, font: NSFont, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: message.text(language))
        label.font = font
        label.textColor = color
        label.preferredMaxLayoutWidth = 340
        return label
    }
}
