import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    static var shared: AppDelegate { NSApp.delegate as! AppDelegate }

    private(set) var windowControllers: Set<BrowserWindowController> = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.mainMenu = MainMenu.make()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let folder = LaunchOptions.current.folder {
            openWindow(at: folder)
        } else if !restore(.saved) {
            openWindow(at: NSHomeDirectory())
        }
        NSApp.activate()
        #if DEBUG
        let options = LaunchOptions.current
        if let folder = options.folder, let output = options.uiTestOutput ?? options.snapshotOutput {
            UITestRunner.run(tree: folder, output: output, filter: options.uiTestFilter)
        }
        #endif
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { newWindow(nil) }
        return true
    }

    /// Quitting in the middle of a copy would leave its temporary files behind.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard OperationCenter.shared.isBusy else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = L("File operations are still running")
        alert.informativeText = L("Quitting cancels them. Items that are already finished stay where they are.")
        alert.addButton(withTitle: L("Continue Operations"))
        alert.addButton(withTitle: L("Cancel Operations and Quit"))
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        Task {
            await OperationCenter.shared.cancelAll()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    /// macOS moves shortcuts such as Command-[ to keys that exist on the keyboard. The UI tests need the
    /// original ones.
    func applicationShouldAutomaticallyLocalizeKeyEquivalents(_ application: NSApplication) -> Bool {
        !LaunchOptions.current.isTesting
    }

    @discardableResult
    func openWindow(at path: String) -> BrowserWindowController {
        let front = NSApp.orderedWindows.first { $0.isVisible && $0.windowController is BrowserWindowController }
        let controller = makeWindow(at: path)
        if let front, let window = controller.window {
            window.setFrame(front.frame.offsetBy(dx: 24, dy: -24), display: false)
        }
        controller.showWindow(nil)
        // scripts/smoke-test.sh looks for this line.
        FileHandle.standardError.write(Data("Ammonite: window opened\n".utf8))
        return controller
    }

    func makeWindow(at path: String) -> BrowserWindowController {
        let controller = BrowserWindowController(path: path)
        windowControllers.insert(controller)
        controller.onClose = { [weak self] in
            self?.windowControllers.remove($0)
            self?.sessionChanged()
        }
        return controller
    }

    @objc func newWindow(_ sender: Any?) {
        openWindow(at: NSHomeDirectory())
    }

    /// Opens a tab next to the frontmost one, on the same folder.
    @objc func newTab(_ sender: Any?) {
        let browser = NSApp.orderedWindows.lazy.compactMap { $0.windowController as? BrowserWindowController }.first
        openTab(at: browser?.path ?? NSHomeDirectory(), in: browser?.window)
    }

    func openTab(at path: String, in window: NSWindow?) {
        guard let window else { return _ = openWindow(at: path) }
        let tab = makeWindow(at: path)
        window.addTabbedWindow(tab.window!, ordered: .above)
        tab.window?.makeKeyAndOrderFront(nil)
        tab.focusFileView()
    }

    @objc func cancelOperations(_ sender: Any?) {
        Task { await OperationCenter.shared.cancelAll() }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(cancelOperations) || OperationCenter.shared.isBusy
    }

    @objc func showSettings(_ sender: Any?) { SettingsWindowController.shared.showWindow(nil) }
}
