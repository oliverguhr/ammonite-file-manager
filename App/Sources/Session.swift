import AppKit

/// The open windows with their tabs and folders, which come back on the next launch. View settings are
/// stored per folder and are not part of it.
struct Session: Codable, Equatable {
    struct Window: Codable, Equatable {
        /// `NSWindow.frameDescriptor`, which also adapts the frame when the screen has changed.
        var frame: String
        /// The folders of the tabs from left to right.
        var tabs: [String]
        var selectedTab: Int
    }

    /// From back to front.
    var windows: [Window] = []

    static var saved: Session {
        get {
            Preferences.defaults.data(forKey: "session").flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
                ?? Session()
        }
        set { Preferences.defaults.set(try? JSONEncoder().encode(newValue), forKey: "session") }
    }
}

extension AppDelegate {
    var session: Session {
        var groups: [[NSWindow]] = []
        let windows = NSApp.windows.filter { ($0.windowController as? BrowserWindowController).map(windowControllers.contains) == true }
        for window in windows where !groups.contains(where: { $0.contains(window) }) {
            groups.append(window.tabGroup?.windows ?? [window])
        }
        // Background tabs and minimized windows are not among the ordered windows.
        let order = NSApp.orderedWindows
        func depth(_ group: [NSWindow]) -> Int { group.compactMap(order.firstIndex).min() ?? .max }
        return Session(windows: groups.sorted { depth($0) > depth($1) }.map { group in
            let selected = group[0].tabGroup?.selectedWindow ?? group[0]
            return Session.Window(
                frame: selected.frameDescriptor,
                tabs: group.map { ($0.windowController as! BrowserWindowController).path },
                selectedTab: group.firstIndex(of: selected) ?? 0
            )
        })
    }

    /// Opens the windows of a session and returns whether there were any.
    func restore(_ session: Session) -> Bool {
        for saved in session.windows {
            guard let first = saved.tabs.first, let window = makeWindow(at: first).window else { continue }
            window.setFrame(from: saved.frame)
            // Otherwise the system setting "Prefer tabs" merges the windows.
            window.tabbingMode = .disallowed
            window.makeKeyAndOrderFront(nil)
            window.tabbingMode = .automatic
            var tabs = [window]
            for path in saved.tabs.dropFirst() {
                let tab = makeWindow(at: path).window!
                tabs.last!.addTabbedWindow(tab, ordered: .above)
                tabs.append(tab)
            }
            if tabs.count > 1, tabs.indices.contains(saved.selectedTab) {
                window.tabGroup?.selectedWindow = tabs[saved.selectedTab]
            }
        }
        return !session.windows.isEmpty
    }

    /// Saves shortly after the last of several changes, so that a crash does not lose the session either.
    func sessionChanged() {
        guard LaunchOptions.current.folder == nil else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(saveSession), object: nil)
        perform(#selector(saveSession), with: nil, afterDelay: 1)
    }

    @objc private func saveSession() { Session.saved = session }

    func applicationWillTerminate(_ notification: Notification) {
        if LaunchOptions.current.folder == nil { saveSession() }
    }
}
