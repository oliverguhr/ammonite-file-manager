import AppKit

/// Files on the clipboard, in the format that Finder and other apps use.
final class FileClipboard {
    static let shared = FileClipboard()
    static let didChange = Notification.Name("FileClipboardDidChange")

    /// UI tests do not touch the clipboard of the user.
    let pasteboard: NSPasteboard = LaunchOptions.current.isTesting ? .withUniqueName() : .general
    private var cutPaths: Set<String> = []
    private var cutChangeCount = 0

    private init() {
        // Another app may have replaced the files that were marked for moving.
        NotificationCenter.default.addObserver(
            self, selector: #selector(notify), name: NSApplication.didBecomeActiveNotification, object: nil
        )
    }

    /// The clipboard has no standard way to mark files for moving, so other apps always copy them.
    func write(_ paths: [String], isCut: Bool) {
        pasteboard.clearContents()
        pasteboard.writeObjects(paths.map { URL(filePath: $0) as NSURL })
        cutPaths = isCut ? Set(paths) : []
        cutChangeCount = pasteboard.changeCount
        notify()
    }

    func write(text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        notify()
    }

    var hasFiles: Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    }

    var paths: [String] {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return (urls as? [URL] ?? []).map(\.path)
    }

    /// Whether the files on the clipboard were cut in this app.
    var isCut: Bool { !cutPaths.isEmpty && pasteboard.changeCount == cutChangeCount }

    func isCut(_ path: String) -> Bool { cutPaths.contains(path) && isCut }

    /// Files can be moved only once.
    func clearAfterMoving() {
        pasteboard.clearContents()
        cutPaths = []
        notify()
    }

    @objc private func notify() {
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
}
