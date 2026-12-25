#if DEBUG
import AppKit

extension UITestRunner {
    static var viewTests: [Test] {
        [
            Test(name: "Icon view shows thumbnails") { ui in
                try await ui.click("entry.readme.txt")
                try await ui.key("2", .command)
                try ui.expectEqual(ui.selectedNames, ["readme.txt"], "the selection survives the switch")
                try await ui.settle(1500)
                await ui.screenshot("light")
                NSApp.appearance = NSAppearance(named: .darkAqua)
                await ui.screenshot("dark")
                try await ui.key("+", .command)
                try await ui.key("+", .command)
                try ui.expect(ui.browser.area.iconView.iconSize == 100, "\(ui.browser.area.iconView.iconSize)")
                try await ui.settle(800)
                await ui.screenshot("larger")
                ui.browser.navigate(to: ui.tree + "/Alpha")
                try await ui.waitForFolder(ui.tree + "/Alpha")
                try ui.expect(ui.browser.area.mode == .list, "other folders keep the default view")
                try await ui.key("[", .command)
                try await ui.waitForFolder(ui.tree)
                try ui.expect(ui.browser.area.mode == .icons, "the view is remembered")
                try await ui.click("entry.Beta", count: 2)
                try await ui.waitForFolder(ui.tree + "/Beta")
                try await ui.key("[", .command)
                try await ui.waitForFolder(ui.tree)
                try await ui.key("1", .command)
            },
            Test(name: "Type-ahead in both views") { ui in
                for view in ["1", "2"] {
                    try await ui.key(view, .command)
                    try await ui.type("ga")
                    try ui.expectEqual(ui.selectedNames, ["Gamma"])
                    try await Task.sleep(for: .seconds(1.1))
                    try await ui.type("file 1")
                    try ui.expectEqual(ui.selectedNames, ["file 1.txt"], "a space belongs to the name")
                    try await ui.type("0")
                    try ui.expectEqual(ui.selectedNames, ["file 10.txt"])
                    try await Task.sleep(for: .seconds(1.1))
                }
                try await ui.key("1", .command)
            },
            Test(name: "Filter narrows the folder") { ui in
                try await ui.key("f", .command)
                try await ui.enter("file")
                try await ui.wait("filtered") { ui.names.count == 4 }
                await ui.screenshot("filtered")
                try await ui.enter("nothing like this")
                _ = try await ui.element("message")
                await ui.screenshot("no-matches")
                try await ui.key(UIDriver.Key.escape)
                try await ui.wait("everything is shown again") { ui.names.contains("Alpha") }
                try ui.expect(ui.window.firstResponder === ui.browser.area.fileView, "the file view has the focus")
            },
        ]
    }
}
#endif
