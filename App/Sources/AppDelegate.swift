import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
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

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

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
