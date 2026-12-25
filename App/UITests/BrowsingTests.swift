#if DEBUG
import AppKit

extension UIDriver {
    var names: [String] { browser.area.folder.visible.map(\.entry.name) }
    var selectedNames: [String] { browser.area.selectedEntries.map(\.name) }
    var status: String { browser.statusBar.label.stringValue }

    func waitForFolder(_ path: String, line: Int = #line) async throws {
        try await wait("\(path) is shown", line: line) {
            self.browser.path == path && !self.browser.area.folder.isLoading
        }
        try await settle()
    }
}

extension UITestRunner {
    static var browsingTests: [Test] {
        [
            Test(name: "List shows the folder") { ui in
                try ui.expectEqual(ui.names.prefix(4), ["Alpha", "Beta", "Empty", "Gamma"], "folders come first")
                try ui.expect(!ui.names.contains(".hidden-file"), "hidden files are not shown")
                try ui.expect(ui.names.contains("Sample.app"), "packages are listed as files")
                try await ui.wait("status") { ui.status.hasPrefix("\(ui.names.count) items — ") }
                try ui.expect(ui.status.hasSuffix(" available"), "the free space is shown")
                try await ui.click("entry.readme.txt")
                try ui.expect(ui.status.hasPrefix("1 of \(ui.names.count) selected (15 bytes)"), ui.status)
                await ui.screenshot("light")
                NSApp.appearance = NSAppearance(named: .darkAqua)
                await ui.screenshot("dark")
            },
            Test(name: "Navigation and history") { ui in
                try await ui.click("entry.Beta", count: 2)
                try await ui.waitForFolder(ui.tree + "/Beta")
                try await ui.click("entry.Inner")
                try await ui.key(UIDriver.Key.down, .command)
                try await ui.waitForFolder(ui.tree + "/Beta/Inner")
                try await ui.key("[", .command)
                try await ui.waitForFolder(ui.tree + "/Beta")
                try await ui.key("]", .command)
                try await ui.waitForFolder(ui.tree + "/Beta/Inner")
                try await ui.key(UIDriver.Key.up, .command)
                try await ui.waitForFolder(ui.tree + "/Beta")
                try ui.expectEqual(ui.selectedNames, ["Inner"], "the folder it came from is selected")
                try await ui.menu("Go", "Back")
                try await ui.waitForFolder(ui.tree + "/Beta/Inner")
                try ui.expect(try ui.menuItem(["Go", "Forward"]).isEnabled, "going forward is possible")
                try await ui.key("h", [.command, .shift])
                try await ui.wait("home folder") { ui.browser.path == NSHomeDirectory() }
            },
            Test(name: "Symbolic links lead to their folder") { ui in
                try await ui.click("entry.link-to-alpha", count: 2)
                try await ui.waitForFolder(ui.tree + "/link-to-alpha")
                try ui.expectEqual(ui.names, ["inner-1.txt", "inner-2.txt"])
            },
            Test(name: "Folders expand in place") { ui in
                try await ui.click("entry.Beta")
                try await ui.key(UIDriver.Key.right)
                _ = try await ui.element("entry.Beta/Inner")
                try await ui.click("entry.Beta/Inner")
                try await ui.key(UIDriver.Key.right)
                _ = try await ui.element("entry.Beta/Inner/Deepest")
                await ui.screenshot("expanded")
                try await ui.key(UIDriver.Key.left)
                try await ui.wait("Inner is collapsed") { !ui.names.contains("Deepest") }
                try await ui.key(UIDriver.Key.left)
                try ui.expectEqual(ui.selectedNames, ["Beta"], "left selects the parent")
            },
            Test(name: "Sorting is remembered per folder") { ui in
                let header = ui.browser.area.listView.headerView!
                try await ui.click(at: header.convert(NSPoint(x: header.headerRect(ofColumn: 2).midX, y: 10), to: nil))
                try await ui.wait("sorted by size") { ui.names.last == "binary.bin" }
                try ui.expect(ui.names.first == "Alpha", "folders stay on top")
                // A second click within this interval would be a double-click.
                try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.1))
                try await ui.click(at: header.convert(NSPoint(x: header.headerRect(ofColumn: 2).midX, y: 10), to: nil))
                try await ui.wait("reversed") { ui.names[4] == "binary.bin" }
                ui.browser.navigate(to: ui.tree + "/Alpha")
                try await ui.waitForFolder(ui.tree + "/Alpha")
                try ui.expect(try ui.menuItem(["View", "Sort By", "Name"]).state == .on, "other folders keep the default")
                try await ui.key("[", .command)
                try await ui.waitForFolder(ui.tree)
                try ui.expectEqual(ui.names[4], "binary.bin", "the order is remembered")
                try await ui.menu("View", "Sort By", "Name")
                try await ui.menu("View", "Sort By", "Folders First")
                try await ui.wait("mixed") { ui.names.first?.hasPrefix("A very long") == true }
                try await ui.menu("View", "Sort By", "Folders First")
            },
            Test(name: "Hidden files and columns can be toggled") { ui in
                try await ui.key(".", [.command, .shift])
                try await ui.wait("hidden files") { ui.names.contains(".hidden-file") && ui.names.contains(".hidden-folder") }
                await ui.screenshot("hidden-files")
                let list = ui.browser.area.listView
                try ui.expect(list.frame.width <= list.superview!.bounds.width, "the columns fit next to the scroll bar")
                try await ui.menu("View", "Show Hidden Files")
                try await ui.wait("hidden again") { !ui.names.contains(".hidden-file") }
                let kind = ui.browser.area.listView.tableColumns[3]
                try await ui.menu("View", "Columns", "Kind")
                try ui.expect(kind.isHidden, "the column is hidden")
                try await ui.menu("View", "Columns", "Kind")
                try ui.expect(!kind.isHidden, "the column is shown again")
            },
            Test(name: "The view follows changes on disk") { ui in
                ui.browser.navigate(to: ui.tree + "/Gamma")
                try await ui.waitForFolder(ui.tree + "/Gamma")
                try await ui.click("entry.gamma.txt")
                let added = ui.tree + "/Gamma/a-new-file.txt"
                try Data("new".utf8).write(to: URL(filePath: added))
                try await ui.wait("the new file appears") { ui.names == ["a-new-file.txt", "gamma.txt"] }
                try ui.expectEqual(ui.selectedNames, ["gamma.txt"], "the selection is kept")
                try Data("longer content".utf8).write(to: URL(filePath: added))
                try await ui.wait("the size is updated") { ui.browser.area.folder.visible.first?.entry.size == 14 }
                try FileManager.default.moveItem(atPath: added, toPath: ui.tree + "/Gamma/z.txt")
                try await ui.wait("the file is renamed") { ui.names == ["gamma.txt", "z.txt"] }
                try FileManager.default.removeItem(atPath: ui.tree + "/Gamma/z.txt")
                try await ui.wait("the file disappears") { ui.names == ["gamma.txt"] }
            },
            Test(name: "Empty and missing folders are explained") { ui in
                ui.browser.navigate(to: ui.tree + "/Empty")
                _ = try await ui.element("message")
                await ui.screenshot("empty")
                ui.browser.navigate(to: ui.tree + "/does-not-exist")
                try await ui.waitForFolder(ui.tree + "/does-not-exist")
                await ui.screenshot("missing")
            },
        ]
    }
}
#endif
