#if DEBUG
@testable import AmmoniteCore
import AppKit

extension UITestRunner {
    static var polishTests: [Test] {
        [
            Test(name: "Session is restored") { ui in
                let delegate = ui.delegate
                ui.browser.navigate(to: ui.tree + "/Alpha")
                try await ui.key("t", .command)
                ui.browser.navigate(to: ui.tree + "/Beta")
                try await ui.key("t", .command)
                ui.browser.navigate(to: ui.tree + "/Gamma")
                ui.window.tabGroup?.selectedWindow = ui.window.tabGroup?.windows[1]
                delegate.openWindow(at: ui.tree)
                ui.window.setFrame(NSRect(x: 120, y: 160, width: 700, height: 440), display: true)
                let session = delegate.session
                try ui.expectEqual(session.windows.map { $0.tabs.map(\.lastComponent) }, [["Alpha", "Beta", "Gamma"], ["tree"]])
                try ui.expectEqual(session.windows[0].selectedTab, 1)

                Session.saved = session
                for browser in delegate.windowControllers { browser.window?.close() }
                try ui.expectEqual(delegate.session, Session(), "everything is closed")
                try ui.expect(delegate.restore(.saved), "windows are opened")
                try await ui.settle(200)
                try ui.expectEqual(delegate.session, session, "the same windows, tabs and frames")
                try ui.expectEqual(ui.browser.path, ui.tree, "the front window is in front again")
            },
            Test(name: "50,000 entries open and scroll quickly") { ui in
                let clock = ContinuousClock()
                for (key, name) in [("1", "list"), ("2", "icons")] {
                    ui.browser.navigate(to: ui.tree)
                    try await ui.waitForFolder(ui.tree)
                    let start = clock.now
                    ui.browser.navigate(to: ui.volume + "/large")
                    try await ui.key(key, .command)
                    try await ui.wait("all entries are listed") { ui.names.count == 50_000 }
                    ui.window.displayIfNeeded()
                    let opened = clock.now - start
                    try ui.expect(opened < .seconds(2), "\(name) opened in \(opened)")

                    // Scrolls like a finger on the trackpad and measures how long every frame takes.
                    let view = ui.browser.area.fileView
                    let scroll = view.enclosingScrollView!
                    var frames: [Duration] = []
                    for step in 1...120 {
                        frames.append(clock.measure {
                            view.scroll(NSPoint(x: 0, y: CGFloat(step) * 130))
                            scroll.reflectScrolledClipView(scroll.contentView)
                            scroll.layoutSubtreeIfNeeded()
                            ui.window.displayIfNeeded()
                        })
                        try await Task.sleep(for: .milliseconds(2))
                    }
                    frames.sort()
                    let (median, slow) = (frames[60], frames[113])
                    print("  \(name): opened in \(opened), frames: median \(median), 95 % below \(slow), maximum \(frames[119])")
                    try ui.expect(slow < .milliseconds(16), "\(name): 95 % of the frames are below \(slow)")
                    // The far end has to work as well.
                    try await ui.key(UIDriver.Key.down)
                    try await ui.key("a", .command)
                    try ui.expectEqual(ui.selectedNames.count, 50_000)
                    view.scroll(NSPoint(x: 0, y: view.bounds.height))
                    await ui.screenshot(name + "-end")
                }
                try await ui.key("1", .command)
            },
            Test(name: "Sidebar works with the keyboard") { ui in
                Preferences.favorites = Favorites([ui.tree + "/Alpha", ui.tree + "/Beta"])
                defer { Preferences.favorites = Favorites([]) }
                _ = try await ui.element("favorite.\(ui.tree)/Beta")
                try await ui.key(UIDriver.Key.tab)
                for _ in 1...6 where ui.window.firstResponder !== ui.find("sidebar") { try await ui.key(UIDriver.Key.tab) }
                try ui.expect(ui.window.firstResponder === ui.find("sidebar"), "Tab leads to the sidebar")
                try await ui.key(UIDriver.Key.down)
                try await ui.key(UIDriver.Key.down)
                try await ui.key(UIDriver.Key.enter)
                try await ui.wait("a favorite is opened") { ui.browser.path.hasPrefix(ui.tree + "/") }
            },
            Test(name: "Menu bar reaches every action") { ui in
                // All of these are available while a file is selected.
                let commands: [(menu: String, title: String, shortcut: String)] = [
                    ("Ammonite", "Settings…", "⌘,"),
                    ("File", "New Window", "⌘N"), ("File", "New Tab", "⌘T"), ("File", "New Folder", "⇧⌘N"),
                    ("File", "Open", "⌘↓"), ("File", "Open With", ""), ("File", "Quick Look", "⌘Y"),
                    ("File", "Get Info", "⌘I"), ("File", "Share…", ""), ("File", "Show in Finder", "⌘R"),
                    ("File", "Open in Terminal", ""), ("File", "Rename", ""), ("File", "Duplicate", "⌘D"),
                    ("File", "Make Alias", "⌃⌘A"), ("File", "Compress", ""), ("File", "Move to Trash", "⌘⌫"),
                    ("File", "Close All Tabs", "⇧⌘W"),
                    ("Edit", "Cut", "⌘X"), ("Edit", "Copy", "⌘C"), ("Edit", "Copy Path", "⌥⌘C"),
                    ("Edit", "Select All", "⌘A"), ("Edit", "Filter…", "⌘F"),
                    ("View", "as List", "⌘1"), ("View", "as Icons", "⌘2"), ("View", "Sort By", ""), ("View", "Columns", ""),
                    ("View", "Show Hidden Files", "⇧⌘."), ("Go", "Enclosing Folder", "⌘↑"), ("Go", "Home", "⇧⌘H"),
                    ("Go", "Edit Path…", "⌘L"),
                ]
                // These need something to act on first.
                let unavailable = [
                    ("File", "Show Package Contents", ""), ("File", "Cancel File Operations", "⌘."), ("File", "Eject", "⌘E"),
                    ("File", "Add to Favorites", "⌃⌘T"), ("Edit", "Undo", "⌘Z"), ("Edit", "Redo", "⇧⌘Z"),
                    ("Edit", "Paste", "⌘V"), ("Edit", "Move Items Here", "⌥⌘V"), ("View", "Larger Icons", "⌘+"),
                    ("View", "Smaller Icons", "⌘-"), ("Go", "Back", "⌘["), ("Go", "Forward", "⌘]"),
                ]
                FileClipboard.shared.pasteboard.clearContents()
                OperationCenter.shared.undoManager.removeAllActions()
                try await ui.click("entry.readme.txt")
                for (menu, title, shortcut) in commands {
                    let item = try ui.menuItem([menu, title])
                    try ui.expectEqual(item.shortcut, shortcut, title)
                    try ui.expect(item.isEnabled, "\(title) is disabled")
                }
                for (menu, title, shortcut) in unavailable {
                    // The fixture is on an ejectable disk image, whose name is part of the title.
                    let item = try title == "Eject" ? ui.menuItem(["File", "Eject “AmmoniteFixture”"]) : ui.menuItem([menu, title])
                    try ui.expectEqual(item.shortcut, shortcut, title)
                    if title != "Eject" { try ui.expect(!item.isEnabled, "\(title) is enabled") }
                }
                // macOS changes the title of this command, depending on whether there are tabs.
                let close = try ui.menuItem(["File", "Close All Tabs"]).menu!.items.first { $0.shortcut == "⌘W" }
                try ui.expect(close?.isEnabled == true, "Close is disabled")
                var owners: [String: String] = [:]
                @MainActor func check(_ menu: NSMenu) throws {
                    // The services depend on the installed apps, and macOS resolves their conflicts.
                    for item in menu.items where item.submenu == nil || item.submenu !== NSApp.servicesMenu {
                        if let submenu = item.submenu { try check(submenu) }
                        guard !item.shortcut.isEmpty else { continue }
                        try ui.expect(owners[item.shortcut] == nil, "\(item.shortcut) belongs to \(owners[item.shortcut] ?? "") and \(item.title)")
                        owners[item.shortcut] = item.title
                    }
                }
                // macOS adds and renames commands as soon as there are tabs.
                try await ui.key("t", .command)
                try await ui.settle(200)
                _ = try ui.menuItem(["File", "Close All Tabs"])
                try check(NSApp.mainMenu!)
                try ui.write(owners.map { "\($0.key)\t\($0.value)" }.sorted().joined(separator: "\n"), to: "shortcuts-with-tabs.txt")
                try await ui.key("w", .command)
                try await ui.settle(200)
                _ = try ui.menuItem(["File", "Close All Tabs"])
                owners = [:]
                try check(NSApp.mainMenu!)
                let list = owners.sorted { $0.value < $1.value }.map { "\($0.key)\t\($0.value)" }
                try ui.write(list.joined(separator: "\n") + "\n", to: "shortcuts.txt")
            },
            Test(name: "Accessibility hierarchy") { ui in
                for (key, name) in [("1", "list"), ("2", "icons")] {
                    try await ui.key(key, .command)
                    try await ui.click("entry.notes.md")
                    var problems: [String] = []
                    let lines = ui.accessibilityTree(of: ui.window, problems: &problems)
                    try ui.write(lines.joined(separator: "\n") + "\n", to: "hierarchy-\(name).txt")
                    try ui.expectEqual(problems, [], "controls need an identifier and a label")
                    for identifier in ["sidebar", "pathbar", "status", "entry.notes.md", "entry.Alpha", key == "1" ? "list" : "icons"] {
                        try ui.expect(lines.contains { $0.contains("[\(identifier)]") }, "\(identifier) is missing in \(name)")
                    }
                }
                try await ui.key("1", .command)
            },
        ]
    }

    /// Every state that a person should look at after a change, in one run. They are drawn by AppKit, so
    /// neither a screen nor a permission is needed.
    static var snapshots: [Test] {
        func both(_ name: String, _ body: @escaping (UIDriver) async throws -> NSWindow?) -> Test {
            Test(name: name) { ui in
                for (appearance, step) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
                    // AppKit draws only windows correctly that were opened in this appearance.
                    try await ui.reset(appearance)
                    ui.browser.showList(nil)
                    let window = try await body(ui)
                    try await ui.settle(300)
                    await ui.screenshot(step, of: window)
                    if let sheet = ui.window.attachedSheet { ui.window.endSheet(sheet, returnCode: .cancel) }
                    if let window, window !== ui.window { window.close() }
                }
            }
        }
        func select(_ ui: UIDriver, _ names: [String]) { ui.browser.area.select(names.map { ui.tree + "/" + $0 }) }
        return [
            both("List") { ui in
                select(ui, ["readme.txt"])
                return nil
            },
            both("Icons") { ui in
                ui.browser.showIcons(nil)
                select(ui, ["Gamma", "image.png"])
                try await ui.settle(700)
                return nil
            },
            both("Selection in the list") { ui in
                select(ui, ["Beta", "Empty", "Gamma", "data.json", "notes.md"])
                return nil
            },
            both("Path bar in edit mode") { ui in
                ui.browser.editPath(nil)
                return nil
            },
            both("Path bar with an invalid path") { ui in
                ui.browser.editPath(nil)
                try await ui.type("/nowhere")
                try await ui.key(UIDriver.Key.enter)
                return nil
            },
            both("Empty folder") { ui in
                ui.browser.navigate(to: ui.tree + "/Empty")
                return nil
            },
            both("Protected folder") { ui in
                ui.browser.navigate(to: ui.tree + "/Empty")
                try await ui.waitForFolder(ui.tree + "/Empty")
                ui.browser.area.message.show(error: .protected, isEmpty: true, isFiltered: false)
                return nil
            },
            both("Conflict dialog") { ui in
                for folder in ["conflict-source", "conflict"] {
                    try FileManager.default.createDirectory(atPath: ui.volume + "/" + folder, withIntermediateDirectories: true)
                    for name in ["report.txt", "summary.txt"] { try ui.write(folder, toFile: "\(ui.volume)/\(folder)/\(name)") }
                }
                ui.browser.navigate(to: ui.volume + "/conflict")
                try await ui.waitForFolder(ui.volume + "/conflict")
                FileClipboard.shared.write(["report.txt", "summary.txt"].map { ui.volume + "/conflict-source/" + $0 }, isCut: false)
                ui.browser.paste(nil)
                return try await ui.sheet()
            },
            both("Info window") { ui in
                let info = InfoWindowController.show([ui.tree + "/readme.txt"])
                return info?.window
            },
            both("Settings") { _ in
                SettingsWindowController.shared.showWindow(nil)
                return SettingsWindowController.shared.window
            },
            both("Progress") { _ in
                let panel = ProgressPanel()
                let control = OperationControl()
                control.update { $0 = OperationProgress(
                    totalBytes: 10_000_000_000, completedBytes: 4_200_000_000, totalItems: 750, completedItems: 312,
                    started: .now - .seconds(60)
                ) }
                panel.add(control, title: L("Copying %@ to “%@”", L("%lld items", 750), "Backup"))
                return panel.showNow()
            },
        ]
    }

    /// Copies between two volumes, because a copy on the same one is a clone and takes no time.
    static var largeCopyTest: Test { Test(name: "Copying 10 GB", timeout: 400) { ui in
        let source = ui.volume + "/10-gb.bin"
        try await ui.run("/usr/bin/truncate", "-s", "10g", source)
        let mount = try await ui.attachSecondVolume("Large", size: "12g", format: "APFS")
        func used() -> Int {
            let values = try? URL(filePath: mount).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
            return (values?.volumeTotalCapacity ?? 0) - (values?.volumeAvailableCapacity ?? 0)
        }
        let before = used()
        ui.browser.navigate(to: mount)
        try await ui.waitForFolder(mount)
        FileClipboard.shared.write([source], isCut: false)
        @MainActor func panel() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.title == "File Operations" } }
        @MainActor func bar() -> Double { (panel().flatMap { ui.find("progress.bar", in: $0) } as? NSProgressIndicator)?.doubleValue ?? 0 }

        try await ui.key("v", .command)
        try await ui.wait("a third is copied", timeout: .seconds(120)) { bar() > 0.33 }
        await ui.screenshot("progress", of: panel())
        try await ui.click("progress.cancel", in: panel())
        try await ui.wait("cancelled", timeout: .seconds(20)) { !OperationCenter.shared.isBusy }
        let staging = "\(mount)/.TemporaryItems/folders.\(getuid())"
        for folder in [mount, staging, staging + "/TemporaryItems"] {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
            try ui.expectEqual(names.filter { !$0.hasPrefix(".") && $0 != "TemporaryItems" }, [], "nothing is left in \(folder)")
        }
        try await ui.wait("the space is free again", timeout: .seconds(20)) { used() - before < 100_000_000 }

        var steps: Set<Int> = []
        let start = ContinuousClock.now
        try await ui.key("v", .command)
        try await ui.wait("copied", timeout: .seconds(300)) {
            steps.insert(Int(bar() * 10))
            return (try? FileManager.default.attributesOfItem(atPath: mount + "/10-gb.bin"))?[.size] as? Int == 10 << 30
        }
        print("  copied in \(ContinuousClock.now - start), progress seen at \(steps.sorted().map { $0 * 10 }) %")
        try ui.expect(steps.count >= 5, "the progress advances: \(steps)")
        try await ui.wait("finished") { !OperationCenter.shared.isBusy }
    } }
}

extension NSMenuItem {
    /// The shortcut the way menus show it.
    fileprivate var shortcut: String {
        guard !keyEquivalent.isEmpty else { return "" }
        let names = ["\u{F700}": "↑", "\u{F701}": "↓", "\u{8}": "⌫"]
        return [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { keyEquivalentModifierMask.contains($0.0) }.map(\.1).joined() + (names[keyEquivalent] ?? keyEquivalent.uppercased())
    }
}

extension UIDriver {
    /// The elements that VoiceOver finds, one per line. Controls without a label or identifier are
    /// reported as problems.
    fileprivate func accessibilityTree(of window: NSWindow, problems: inout [String]) -> [String] {
        var lines: [String] = []
        let controls: Set<NSAccessibility.Role> = [.button, .slider, .textField, .popUpButton, .checkBox, .radioButton, .outline, .list]
        func visit(_ element: Any, depth: Int, isInToolbar: Bool) {
            guard let element = element as? any NSAccessibilityProtocol, depth < 30 else { return }
            let role = element.accessibilityRole() ?? .unknown
            let identifier = element.accessibilityIdentifier() ?? ""
            let label = [element.accessibilityLabel(), element.accessibilityTitle()].compactMap(\.self).first { !$0.isEmpty } ?? ""
            let value = (element.accessibilityValue() as? String) ?? ""
            let text = [label, value].filter { !$0.isEmpty }.joined(separator: " = ")
            lines.append(String(repeating: "  ", count: depth) + "\(role.rawValue) [\(identifier)] \(text)")
            // The window buttons and the toolbar belong to macOS, which offers no identifier for its buttons.
            let isOurs = element.accessibilitySubrole().map { subrole in
                ![.closeButton, .minimizeButton, .zoomButton, .fullScreenButton, .sortButton].contains(subrole)
            } ?? true
            if controls.contains(role), isOurs, text.isEmpty || identifier.isEmpty && !isInToolbar {
                problems.append(lines.last!.trimmingCharacters(in: .whitespaces))
            }
            // The row elements of a table are private, but their cells are ordinary views.
            var cells: [Any] = []
            (element as? NSTableView)?.enumerateAvailableRowViews { row, _ in
                cells += (0..<row.numberOfColumns).compactMap { row.view(atColumn: $0) }
            }
            if let icons = element as? NSCollectionView { cells = icons.visibleItems().map(\.view) }
            // The element between a collection view and its items has no name of its own.
            // The parts of a scroll bar belong to macOS.
            if role == .scrollBar { return }
            for child in cells.isEmpty || element is NSTableView ? cells + (element.accessibilityChildren() ?? []) : cells {
                visit(child, depth: depth + 1, isInToolbar: isInToolbar || role == .toolbar)
            }
        }
        visit(window, depth: 0, isInToolbar: false)
        return lines
    }
}
#endif
