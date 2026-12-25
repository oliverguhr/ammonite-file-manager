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
