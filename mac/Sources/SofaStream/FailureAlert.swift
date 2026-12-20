import AppKit

/// A normal Mac alert: attached to the window when there is one, on its own when the action came
/// from the menu bar.
@MainActor
enum FailureAlert {
    static func show(title: String, text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        if let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }), window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else {
            NSApp.activate()
            alert.runModal()
        }
    }
}
