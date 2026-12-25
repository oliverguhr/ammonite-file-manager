#if DEBUG
import AppKit

extension UIDriver {
    var pathField: NSTextField? { find("pathbar.field") as? NSTextField }

    /// Replaces the text of the focused field the way pasting does.
    func enter(_ text: String) async throws {
        guard let editor = window.firstResponder as? NSTextView else { throw UITestFailure(description: "no text field has the focus") }
        editor.insertText(text, replacementRange: NSRange(location: 0, length: (editor.string as NSString).length))
        try await settle()
    }
}

extension UITestRunner {
    static var pathBarTests: [Test] {
        [
            Test(name: "Path bar edit mode") { ui in
                try await ui.key("l", .command)
                try await ui.wait("edit mode") { ui.pathField != nil }
                try ui.expectEqual(ui.pathField!.stringValue, ui.tree)
                await ui.screenshot("editing")

                try await ui.enter(ui.tree + "/Beta/Inner")
                try await ui.key(UIDriver.Key.enter)
                try await ui.waitForFolder(ui.tree + "/Beta/Inner")
                try ui.expect(ui.pathField == nil, "Return ends the edit mode")

                try await ui.key("l", .command)
                try await ui.enter("/usr")
                try await ui.key(UIDriver.Key.escape)
                try ui.expect(ui.pathField == nil, "Escape cancels")
                try ui.expectEqual(ui.browser.path, ui.tree + "/Beta/Inner")
                try ui.expect(ui.window.firstResponder === ui.browser.area.fileView, "the file view has the focus again")
            },
            Test(name: "Path bar marks invalid paths") { ui in
                try await ui.key("l", .command)
                try await ui.enter("/no/such/folder")
                try await ui.key(UIDriver.Key.enter)
                _ = try await ui.element("pathbar.invalid")
                try ui.expect(ui.pathField != nil, "the field stays open")
                try ui.expect(ui.window.attachedSheet == nil && NSApp.modalWindow == nil, "no dialog opens")
                try ui.expectEqual(ui.browser.path, ui.tree)
                await ui.screenshot("invalid")
                try await ui.enter("~")
                try ui.expect(ui.find("pathbar.invalid") == nil, "editing removes the mark")
                try await ui.key(UIDriver.Key.enter)
                try await ui.wait("home folder") { ui.browser.path == NSHomeDirectory() }
            },
            Test(name: "Path bar completes with Tab") { ui in
                try await ui.key("l", .command)
                try await ui.enter(ui.tree + "/be")
                try await ui.key(UIDriver.Key.tab)
                try await ui.wait("completion") { ui.pathField?.stringValue == ui.tree + "/Beta/" }
                try await ui.key(UIDriver.Key.tab)
                try await ui.wait("completion") { ui.pathField?.stringValue == ui.tree + "/Beta/Inner/" }
                try await ui.key(UIDriver.Key.enter)
                try await ui.waitForFolder(ui.tree + "/Beta/Inner")
            },
            Test(name: "A path to a file selects the file") { ui in
                try await ui.key("l", .command)
                try await ui.enter("  \"\(ui.tree)/Alpha/inner-2.txt\"\n")
                try await ui.key(UIDriver.Key.enter)
                try await ui.waitForFolder(ui.tree + "/Alpha")
                try ui.expectEqual(ui.selectedNames, ["inner-2.txt"])
            },
            Test(name: "Clicks on the path bar") { ui in
                ui.browser.navigate(to: ui.tree + "/Beta/Inner")
                try await ui.waitForFolder(ui.tree + "/Beta/Inner")
                try await ui.click("pathbar.segment." + ui.tree)
                try await ui.waitForFolder(ui.tree)
                try ui.expectEqual(ui.selectedNames, ["Beta"], "the folder it came from is selected")

                let segment = try await ui.element("pathbar.segment." + ui.tree)
                try ui.expectEqual(segment.menu?.items.map(\.title), ["Copy Path", "Open in Terminal"])

                let bar = try await ui.element("pathbar")
                try await ui.click(at: bar.convert(NSPoint(x: bar.bounds.maxX - 4, y: 4), to: nil))
                try ui.expect(ui.pathField != nil, "a click on the empty area starts the edit mode")
            },
            Test(name: "Long paths are truncated in the middle") { ui in
                let deep = ui.tree + "/Beta/Inner/Deepest"
                ui.browser.navigate(to: deep)
                try await ui.waitForFolder(deep)
                ui.window.setContentSize(NSSize(width: 640, height: 400))
                _ = try await ui.element("pathbar.ellipsis")
                let last = try await ui.element("pathbar.segment." + deep)
                try ui.expect(last.frame.width >= last.intrinsicContentSize.width, "the current folder is readable")
                try ui.expect(ui.find("pathbar.segment./") != nil, "the root stays visible")
                await ui.screenshot("narrow")
                let menu = (ui.find("pathbar.ellipsis") as! NSPopUpButton).menu!
                try ui.expect(menu.items.contains { $0.title == "private" }, "hidden segments are in the menu")
            },
        ]
    }
}
#endif
