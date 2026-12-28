#if DEBUG
import AppKit
import QuickLookUI

/// Quick Look, drag and drop, menus, tabs, sidebar and the secondary windows.
extension UITestRunner {
    static var integrationTests: [Test] {
        [
            Test(name: "Quick Look follows the selection") { ui in
                try await ui.click("entry.notes.md")
                try await ui.key(UIDriver.Key.space)
                let panel = QLPreviewPanel.shared()!
                try await ui.wait("the panel opens") { panel.isVisible && panel.dataSource === ui.browser }
                try ui.expectEqual(panel.currentPreviewItem?.previewItemURL?.lastPathComponent, "notes.md")
                try await ui.settle(700)
                await ui.screenshot("panel", of: panel)
                try await ui.key(UIDriver.Key.down)
                try await ui.wait("the next file") {
                    panel.currentPreviewItem?.previewItemURL?.lastPathComponent == "readme.txt"
                }
                try ui.expectEqual(ui.selectedNames, ["readme.txt"])
                try await ui.click("entry.image.png")
                try await ui.click("entry.readme.txt", .command)
                try await ui.wait("both are shown") { panel.dataSource?.numberOfPreviewItems(in: panel) == 2 }
                try await ui.key("y", .command)
                // The panel waits for its closing animation, which never ends while the display sleeps.
                if CGDisplayIsAsleep(CGMainDisplayID()) == 0 {
                    try await ui.wait("the panel closes") { !panel.isVisible }
                }
            },
            Test(name: "Drop files in both views") { ui in
                let files = ["a.txt": "A", "b.txt": "B"]
                let folder = try await ui.openFolder("drop", files: files.merging(["c.txt": "C"]) { $1 })
                try FileManager.default.createDirectory(atPath: folder + "/target", withIntermediateDirectories: true)
                try await ui.wait("the folder appears") { ui.names.contains("target") }
                let area = ui.browser.area
                for (view, name) in [("1", "a.txt"), ("2", "b.txt")] {
                    try await ui.key(view, .command)
                    try await ui.click("entry." + name)
                    let point = ui.center(of: try await ui.element("entry.target"))
                    let info = FakeDraggingInfo([folder + "/" + name], at: point)
                    let target = area.fileView
                    try ui.expectEqual(target.draggingUpdated(info), .move, "files move within a volume")
                    try ui.expect(ui.find("drop-highlight") != nil, "the folder is highlighted")
                    await ui.screenshot(view == "1" ? "list" : "icons")
                    info.draggingSourceOperationMask = .copy
                    try ui.expectEqual(target.draggingUpdated(info), .copy, "Option copies")
                    info.draggingSourceOperationMask = .generic
                    try ui.expectEqual(target.draggingUpdated(info), .generic, "Command moves")
                    let own = FakeDraggingInfo([folder + "/target"], at: point)
                    try ui.expectEqual(target.draggingUpdated(own), [], "a folder does not go into itself")
                    try ui.expect(target.performDragOperation(info), "the drop is accepted")
                    target.draggingEnded(info)
                    try await ui.wait("moved") { FileManager.default.fileExists(atPath: folder + "/target/" + name) }
                    try ui.expect(ui.find("drop-highlight") == nil, "the highlight disappears")
                }
                try await ui.wait("the view is up to date") { ui.names == ["target", "c.txt"] }
                try ui.expectEqual(area.draggingItems(in: area.fileView, start: .zero).count, 0)
                try await ui.key("a", .command)
                let items = area.draggingItems(in: area.fileView, start: .zero)
                try ui.expectEqual(items.map { ($0.item as? NSURL)?.lastPathComponent }, ["target", "c.txt"])
            },
            Test(name: "Folders spring open") { ui in
                let point = ui.center(of: try await ui.element("entry.Beta"))
                let info = FakeDraggingInfo([ui.tree + "/readme.txt"], at: point)
                try ui.expectEqual(ui.browser.area.fileView.draggingEntered(info), .move)
                try await ui.waitForFolder(ui.tree + "/Beta")
                await ui.screenshot("opened")
                ui.browser.area.fileView.draggingExited(info)
                try ui.expect(ui.find("drop-highlight") == nil, "nothing is highlighted")
            },
            Test(name: "A click in a background window selects") { ui in
                for view in ["1", "2"] {
                    try await ui.key(view, .command)
                    _ = try await ui.element("entry.notes.md")
                    let area = ui.browser.area.fileView
                    // Without the edges, where the window and the sidebar are resized.
                    let frame = area.frame(of: ui.tree + "/notes.md")!.intersection(area.visibleRect.insetBy(dx: 8, dy: 0))
                    for x in stride(from: frame.minX + 1, to: frame.maxX, by: 4) {
                        for y in stride(from: frame.minY + 1, to: frame.maxY, by: 4) {
                            let hit = ui.window.contentView!.superview!.hitTest(area.convert(NSPoint(x: x, y: y), to: nil))
                            try ui.expect(
                                hit?.acceptsFirstMouse(for: nil) == true,
                                "view \(view): \(hit.map { "\(type(of: $0))" } ?? "nothing") ignores a click at \(x), \(y)"
                            )
                        }
                    }
                }
                try await ui.key("1", .command)
            },
            Test(name: "Context menu acts on the clicked entry") { ui in
                for view in ["1", "2"] {
                    try await ui.key(view, .command)
                    try await ui.click("entry.notes.md")
                    try await ui.click("entry.readme.txt", .command)
                    var titles = try await ui.contextMenu(on: "entry.notes.md").items.map(\.title)
                    try ui.expectEqual(ui.selectedNames, ["notes.md", "readme.txt"], "a selected entry keeps the selection")
                    for title in [
                        "Open", "Open With", "Get Info", "Rename", "Duplicate", "Compress", "Cut", "Copy", "Copy Path", "Open in Terminal",
                        "Show in Finder", "Share…", "Move to Trash",
                    ] { try ui.expect(titles.contains(title), "\(title) is missing") }
                    let menu = try await ui.contextMenu(on: "entry.data.json")
                    try ui.expectEqual(ui.selectedNames, ["data.json"], "another entry is selected first")
                    menu.performActionForItem(at: menu.indexOfItem(withTitle: "Cut"))
                    try ui.expect(FileClipboard.shared.isCut(ui.tree + "/data.json"), "the file is marked for moving")
                    try ui.expect(try await ui.element("entry.data.json").alphaValue == 0.5, "the cut file is dimmed")
                    menu.performActionForItem(at: menu.indexOfItem(withTitle: "Copy Path"))
                    try ui.expectEqual(FileClipboard.shared.pasteboard.string(forType: .string), ui.tree + "/data.json")
                    let area = ui.browser.area.fileView
                    let corner = area.convert(NSPoint(x: area.visibleRect.maxX - 4, y: area.visibleRect.maxY - 4), to: nil)
                    titles = ui.contextMenu(at: corner).items.map(\.title)
                    try ui.expect(titles.contains("New Folder") && !titles.contains("Rename"), "\(titles)")
                    try ui.expectEqual(ui.selectedNames, [])
                }
                try await ui.key("1", .command)
            },
            Test(name: "Open With and package contents") { ui in
                try await ui.click("entry.readme.txt")
                let menu = try ui.menuItem(["File", "Open With", "Other…"]).menu!
                try ui.expect(menu.items[0].title.hasSuffix("(default)"), menu.items[0].title)
                try ui.expect(menu.items.last!.title.hasPrefix("Change Default App for"), menu.items.last!.title)
                try ui.expect(!(try ui.menuItem(["File", "Show Package Contents"]).isEnabled), "not a package")
                try await ui.click("entry.Sample.app")
                try await ui.menu("File", "Show Package Contents")
                try await ui.waitForFolder(ui.tree + "/Sample.app")
                try ui.expectEqual(ui.names, ["Contents"])
            },
            Test(name: "Tabs") { ui in
                let first = ui.window
                try await ui.key("t", .command)
                try await ui.wait("a second tab") { first.tabGroup?.windows.count == 2 }
                try ui.expect(ui.window !== first, "the new tab is active")
                try ui.expectEqual(ui.browser.path, ui.tree, "it shows the same folder")
                ui.browser.navigate(to: ui.tree + "/Alpha")
                try await ui.waitForFolder(ui.tree + "/Alpha")
                try await ui.settle(300)
                await ui.screenshot("two-tabs")
                try await ui.key("w", .command)
                try await ui.wait("one tab is left") { (first.tabGroup?.windows.count ?? 1) == 1 }
                try ui.expect(first.isVisible, "the first tab is still open")
                try await ui.key("n", .command)
                try await ui.wait("another window") {
                    NSApp.orderedWindows.count { $0.isVisible && $0.windowController is BrowserWindowController } == 2
                }
                try ui.expect(ui.window !== first && ui.window.tabGroup?.windows.contains(first) != true, "it is not a tab")
            },
            Test(name: "Favorites and sidebar") { ui in
                for name in ["Alpha", "Beta"] {
                    try await ui.click("entry." + name)
                    try await ui.menu("File", "Add to Favorites")
                    _ = try await ui.element("favorite.\(ui.tree)/\(name)")
                }
                await ui.screenshot("favorites")
                try await ui.click("favorite.\(ui.tree)/Alpha")
                try await ui.waitForFolder(ui.tree + "/Alpha")
                let list = try await ui.element("sidebar") as! NSOutlineView
                try ui.expectEqual(list.selectedRow, 1, "the current folder is highlighted")

                let section = list.item(atRow: 0)
                let new = FakeDraggingInfo([ui.tree + "/Gamma"], at: .zero)
                new.draggingSourceOperationMask.insert(.link)
                try ui.expectEqual(list.dataSource?.outlineView?(list, validateDrop: new, proposedItem: section, proposedChildIndex: 1), .link)
                try ui.expectEqual(list.dataSource?.outlineView?(list, acceptDrop: new, item: section, childIndex: 1), true)
                try ui.expectEqual(Preferences.favorites.paths.map(\.lastComponent), ["Alpha", "Gamma", "Beta"])
                try ui.expect(FileManager.default.fileExists(atPath: ui.tree + "/Gamma"), "the folder stays where it is")
                let file = FakeDraggingInfo([ui.tree + "/readme.txt"], at: .zero)
                try ui.expectEqual(list.dataSource?.outlineView?(list, validateDrop: file, proposedItem: section, proposedChildIndex: 1), [])
                try ui.expectEqual(
                    list.dataSource?.outlineView?(
                        list, validateDrop: file, proposedItem: list.item(atRow: 1), proposedChildIndex: NSOutlineViewDropOnItemIndex
                    ), .move, "files can be dropped on a favorite"
                )
                ui.browser.navigate(to: ui.tree)
                try await ui.waitForFolder(ui.tree)
                for name in ["Alpha", "Beta", "Gamma"] {
                    try await ui.click("entry." + name)
                    try await ui.menu("File", "Remove from Favorites")
                }
                try ui.expectEqual(Preferences.favorites.paths, [])
            },
            Test(name: "Volumes can be ejected") { ui in
                _ = try await ui.element("sidebar./")
                let mount = try await ui.attachSecondVolume("Ejectable", size: "10m", format: "HFS+")
                ui.browser.navigate(to: mount)
                try await ui.waitForFolder(mount)
                try ui.expect(try ui.menuItem(["File", "Eject “Ejectable”"]).isEnabled, "the volume can be ejected")
                try await ui.key("e", .command)
                try await ui.wait("ejected", timeout: .seconds(15)) {
                    (try? URL(filePath: mount).resourceValues(forKeys: [.isVolumeKey]))?.isVolume != true
                }
            },
            Test(name: "Info window") { ui in
                try await ui.click("entry.Beta")
                try await ui.key("i", .command)
                @MainActor func info() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.windowController is InfoWindowController } }
                try await ui.wait("the window opens") { info() != nil }
                @MainActor func text(_ name: String) -> String { (ui.find("info." + name, in: info()) as? NSTextField)?.stringValue ?? "" }
                try await ui.wait("the size is computed") { text("size").contains("3 items") }
                try ui.expectEqual(text("path"), ui.tree + "/Beta")
                try ui.expectEqual(text("kind"), "Folder")
                try ui.expectEqual(text("permissions"), "rwxr-xr-x")
                await ui.screenshot("folder", of: info())
                info()?.close()
                try await ui.click("entry.binary.bin")
                try await ui.click("entry.data.json", .command)
                try await ui.menu("File", "Get Info")
                try await ui.wait("the sum of both") { text("size").contains("2,500,032") }
                NSApp.appearance = NSAppearance(named: .darkAqua)
                await ui.screenshot("two-files-dark", of: info())
                info()?.close()
            },
            Test(name: "Settings take effect") { ui in
                try await ui.key(",", .command)
                let window = SettingsWindowController.shared.window!
                try await ui.wait("the window opens") { window.isVisible }
                await ui.screenshot("light", of: window)
                @MainActor func choose(_ index: Int, in name: String) async throws {
                    let popUp = try await ui.element("settings." + name, in: window) as! NSPopUpButton
                    popUp.selectItem(at: index)
                    popUp.sendAction(popUp.action, to: popUp.target)
                }
                try await choose(1, in: "view")
                try await ui.wait("icons") { ui.browser.area.mode == .icons }
                try await choose(0, in: "view")
                try await choose(1, in: "order")
                try await ui.wait("descending") { ui.names.first == "Gamma" }
                try await choose(0, in: "order")
                try await ui.click("settings.folders-first", in: window)
                try await ui.wait("mixed") { ui.names.first?.hasPrefix("A very long") == true }
                try await ui.click("settings.folders-first", in: window)
                try await choose(1, in: "return")
                window.close()
                try await ui.click("entry.Gamma")
                try await ui.key(UIDriver.Key.enter)
                try await ui.waitForFolder(ui.tree + "/Gamma")
                Preferences.returnRenames = true
            },
        ]
    }
}

extension UIDriver {
    /// Builds the context menu without showing it, because an open menu blocks the app.
    fileprivate func contextMenu(at point: NSPoint) -> NSMenu {
        let event = NSEvent.mouseEvent(
            with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!
        return browser.area.fileView.menu(for: event)!
    }

    fileprivate func contextMenu(on identifier: String) async throws -> NSMenu {
        contextMenu(at: center(of: try await element(identifier)))
    }

    /// Attaches a disk image next to the one of the fixture, because images cannot be nested.
    /// scripts/fixtures.sh removes it again.
    func attachSecondVolume(_ name: String, size: String, format: String) async throws -> String {
        let mount = (volume as NSString).deletingLastPathComponent + "/second"
        try FileManager.default.createDirectory(atPath: mount, withIntermediateDirectories: true)
        try await run("/usr/bin/hdiutil", "create", "-quiet", "-size", size, "-type", "SPARSE", "-fs", format, "-volname", name, mount)
        try await run("/usr/bin/hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", mount, mount + ".sparseimage")
        return mount
    }

    func run(_ tool: String, _ arguments: String...) async throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        try process.run()
        try await wait("\(tool) \(arguments[0])", timeout: .seconds(20)) { !process.isRunning }
        try expect(process.terminationStatus == 0, "\(tool) \(arguments[0]) failed")
    }
}

/// Stands in for the window server, which performs real drags and cannot be automated.
final class FakeDraggingInfo: NSObject, NSDraggingInfo {
    var draggingSourceOperationMask: NSDragOperation = [.copy, .move, .generic]
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingLocation: NSPoint
    var draggingDestinationWindow: NSWindow? { nil }
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    init(_ paths: [String], at point: NSPoint) {
        draggingLocation = point
        draggingPasteboard.writeObjects(paths.map { URL(filePath: $0) as NSURL })
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
#endif
