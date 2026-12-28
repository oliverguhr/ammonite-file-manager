#if DEBUG
import AppKit

/// Used instead of `NSApplication` while the UI tests run.
///
/// macOS never activates an app while the screen is locked or another app keeps the focus, and an
/// inactive app has no key window. This class treats the frontmost window as the key window in that
/// case, so that the tests give the same result on an unattended machine.
final class TestApplication: NSApplication {
    override var isActive: Bool { true }
    var isReallyActive: Bool { super.isActive }

    override var keyWindow: NSWindow? {
        super.keyWindow ?? modalWindow ?? front { $0.canBecomeKey }.map { $0.attachedSheet ?? $0 }
    }

    override var mainWindow: NSWindow? {
        super.mainWindow ?? front { $0.canBecomeMain }
    }

    private func front(where condition: (NSWindow) -> Bool) -> NSWindow? {
        orderedWindows.first { $0.isVisible && $0.sheetParent == nil && condition($0) }
    }

    /// An app without a key window ignores key events, so they are passed on as if it had one. This also
    /// happens to an active app when several instances compete for the focus.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown, super.keyWindow == nil, let keyWindow else { return super.sendEvent(event) }
        if keyWindow.performKeyEquivalent(with: event) || mainMenu?.performKeyEquivalent(with: event) == true { return }
        keyWindow.sendEvent(event)
    }

    /// Draws the window as active, with colored controls and an emphasized selection.
    func markKeyWindow() {
        guard super.keyWindow == nil else { return }
        keyWindow?.becomeKey()
        mainWindow?.becomeMain()
    }

    static func install() {
        _ = TestApplication.shared
        for (original, replacement) in [
            (#selector(getter: NSWindow.isKeyWindow), #selector(getter: NSWindow.isTestKeyWindow)),
            (#selector(getter: NSWindow.isMainWindow), #selector(getter: NSWindow.isTestMainWindow)),
        ] {
            method_exchangeImplementations(
                class_getInstanceMethod(NSWindow.self, original)!,
                class_getInstanceMethod(NSWindow.self, replacement)!
            )
        }
    }
}

extension NSWindow {
    @objc fileprivate var isTestKeyWindow: Bool { NSApp.keyWindow === self }
    @objc fileprivate var isTestMainWindow: Bool { NSApp.mainWindow === self }
}
#endif
