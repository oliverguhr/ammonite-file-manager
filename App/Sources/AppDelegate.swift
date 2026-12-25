import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate { NSApp.delegate as! AppDelegate }

    private var windowControllers: Set<BrowserWindowController> = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.mainMenu = MainMenu.make()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        openWindow(at: LaunchOptions.current.folder ?? NSHomeDirectory())
        NSApp.activate()
        #if DEBUG
        let options = LaunchOptions.current
        if let folder = options.folder, let output = options.uiTestOutput {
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
        let controller = BrowserWindowController(path: path)
        windowControllers.insert(controller)
        controller.onClose = { [weak self] in self?.windowControllers.remove($0) }
        controller.showWindow(nil)
        // scripts/smoke-test.sh looks for this line.
        FileHandle.standardError.write(Data("Ammonite: window opened\n".utf8))
        return controller
    }

    @objc func newWindow(_ sender: Any?) {
        openWindow(at: NSHomeDirectory())
    }
}
