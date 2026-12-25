#if DEBUG
import AppKit

/// File operations. They work in folders of their own on the temporary disk image.
extension UITestRunner {
    static var operationTests: [Test] {
        [
            Test(name: "Rename in both views") { ui in
                let folder = try await ui.openFolder("rename", files: ["one.txt": "1", "two.txt": "2"])
                for view in ["1", "2"] {
                    try await ui.key(view, .command)
                    try await ui.click("entry.one.txt")
                    try await ui.key(UIDriver.Key.enter)
                    _ = try await ui.element("rename")
                    await ui.screenshot(view == "1" ? "list" : "icons")
                    try await ui.type("new name")
                    // This shortcut belongs to the text field, not to the selected file.
                    try await ui.key(UIDriver.Key.backspace, .command)
                    try await ui.type("three")
                    try await ui.key(UIDriver.Key.enter)
                    try await ui.wait("renamed") { ui.names == ["three.txt", "two.txt"] }
                    try ui.expectEqual(ui.selectedNames, ["three.txt"])
                    try ui.expect(ui.window.firstResponder === ui.browser.area.fileView, "the file view has the focus")
                    try await ui.key("z", .command)
                    try await ui.wait("undone") { ui.names == ["one.txt", "two.txt"] }
                    try await ui.key("z", [.command, .shift])
                    try await ui.wait("redone") { ui.names == ["three.txt", "two.txt"] }
                    try await ui.key("z", .command)
                    try await ui.wait("undone again") { ui.names == ["one.txt", "two.txt"] }
                    try ui.expectEqual(ui.content(folder + "/one.txt"), "1")
                }
                try await ui.key("1", .command)
                try await ui.click("entry.one.txt")
                try await ui.key(UIDriver.Key.f2)
                try await ui.type("other")
                try await ui.key(UIDriver.Key.escape)
                try ui.expect(ui.find("rename") == nil, "Escape ends renaming")
                try ui.expectEqual(ui.names, ["one.txt", "two.txt"])

                try await ui.key(UIDriver.Key.enter)
                try await ui.type("two")
                try await ui.key(UIDriver.Key.enter)
                let sheet = try await ui.sheet()
                await ui.screenshot("name-exists", of: sheet)
                try await ui.click("error.ok", in: sheet)
                try ui.expectEqual(ui.content(folder + "/two.txt"), "2", "nothing is overwritten")
            },
            Test(name: "Copy, cut and paste") { ui in
                let target = try await ui.openFolder("paste/target")
                let folder = try await ui.openFolder("paste", files: ["a.txt": "A", "b.txt": "B"], listed: 3)
                try await ui.click("entry.a.txt")
                try await ui.key("c", .command)
                try await ui.key("v", .command)
                try await ui.wait("a copy next to the original") { ui.names.contains("a 2.txt") }
                try ui.expectEqual(ui.selectedNames, ["a 2.txt"])
                try await ui.click("entry.a.txt")
                try await ui.key("x", .command)
                try ui.expect(try await ui.element("entry.a.txt").alphaValue == 0.5, "the cut file is dimmed")
                await ui.screenshot("cut")
                try await ui.click("entry.target", count: 2)
                try await ui.waitForFolder(target)
                try await ui.key("v", .command)
                try await ui.wait("moved") { ui.names == ["a.txt"] }
                try ui.expect(!FileManager.default.fileExists(atPath: folder + "/a.txt"), "the original is gone")
                try ui.expect(!(try ui.menuItem(["Edit", "Paste"]).isEnabled), "cut files are pasted only once")
                try await ui.key(UIDriver.Key.up, .command)
                try await ui.waitForFolder(folder)
                try await ui.click("entry.b.txt")
                try await ui.key("c", .command)
                ui.browser.navigate(to: target)
                try await ui.waitForFolder(target)
                try await ui.key("v", [.command, .option])
                try await ui.wait("moved") { ui.names == ["a.txt", "b.txt"] }
                try ui.expect(!FileManager.default.fileExists(atPath: folder + "/b.txt"), "the original is gone")
                try await ui.key("z", .command)
                try await ui.wait("undone") { FileManager.default.fileExists(atPath: folder + "/b.txt") }
            },
            Test(name: "Conflicts are resolved in a dialog") { ui in
                let files = ["a.txt": "new a", "b.txt": "new b", "c.txt": "new c"]
                let target = try await ui.openFolder("conflict/target", files: files.mapValues { _ in "old" })
                try await ui.openFolder("conflict", files: files, listed: 4)
                try await ui.click("entry.a.txt")
                try await ui.click("entry.c.txt", .shift)
                try await ui.key("c", .command)
                ui.browser.navigate(to: target)
                try await ui.waitForFolder(target)
                try await ui.key("v", .command)
                var sheet = try await ui.sheet()
                await ui.screenshot("dialog", of: sheet)
                await ui.screenshot("window", of: ui.window)
                try await ui.click("conflict.skip", in: sheet)
                try await ui.wait("the next question") { ui.window.attachedSheet.map { $0 !== sheet } ?? false }
                sheet = try await ui.sheet()
                try await ui.click("conflict.apply-to-all", in: sheet)
                try await ui.click("conflict.replace", in: sheet)
                try await ui.wait("replaced") { ui.content(target + "/c.txt") == "new c" }
                try ui.expectEqual(ui.content(target + "/a.txt"), "old", "skipped")
                try ui.expectEqual(ui.content(target + "/b.txt"), "new b")
                try ui.expect(ui.window.attachedSheet == nil, "no further question")
                try await ui.wait("the operation ends") { !OperationCenter.shared.isBusy }
                try await ui.key("z", .command)
                try await ui.wait("undone") { ui.content(target + "/c.txt") == "old" && ui.content(target + "/b.txt") == "old" }
                try await ui.wait("the operation ends") { !OperationCenter.shared.isBusy }
                try await ui.key("v", .command)
                sheet = try await ui.sheet()
                try await ui.click("conflict.apply-to-all", in: sheet)
                try await ui.key(UIDriver.Key.enter)
                try await ui.wait("both are kept") { ui.names.count == 6 }
                try ui.expectEqual(ui.content(target + "/a 2.txt"), "new a")
                try await ui.key("v", .command)
                _ = try await ui.sheet()
                try await ui.key(UIDriver.Key.escape)
                try await ui.wait("the operation ends") { !OperationCenter.shared.isBusy }
                try ui.expectEqual(ui.names.count, 6, "Escape cancels")
            },
            Test(name: "Move to Trash and undo") { ui in
                let folder = try await ui.openFolder("trash", files: ["a.txt": "A", "b.txt": "B"])
                try await ui.click("entry.a.txt")
                try await ui.key(UIDriver.Key.backspace, .command)
                try await ui.wait("moved to the Trash") { ui.names == ["b.txt"] }
                let trash = "\(ui.volume)/.Trashes/\(getuid())/a.txt"
                try ui.expectEqual(ui.content(trash), "A", "the file is in the Trash")
                try ui.expectEqual(try ui.menuItem(["Edit", "Undo Move to Trash"]).isEnabled, true)
                try await ui.key("z", .command)
                try await ui.wait("restored") { ui.names == ["a.txt", "b.txt"] }
                try ui.expectEqual(ui.content(folder + "/a.txt"), "A")
            },
            Test(name: "New folder, duplicate, alias and compress") { ui in
                let folder = try await ui.openFolder("commands", files: ["a.txt": "A"])
                try await ui.key("n", [.command, .shift])
                _ = try await ui.element("rename")
                try await ui.type("Things")
                try await ui.key(UIDriver.Key.enter)
                try await ui.wait("the folder is created") { ui.names == ["Things", "a.txt"] }
                try await ui.click("entry.a.txt")
                try await ui.key("d", .command)
                try await ui.wait("duplicated") { ui.names.contains("a copy.txt") }
                try await ui.click("entry.a.txt")
                try await ui.key("a", [.command, .control])
                try await ui.wait("alias") { ui.names.contains("a alias.txt") }
                try await ui.click("entry.a alias.txt")
                try await ui.key("a", .command)
                try await ui.menu("File", "Compress")
                try await ui.wait("archive") { ui.names.contains("Archive.zip") }
                await ui.screenshot("results")
                try await ui.key("z", .command)
                try await ui.wait("undone") { !FileManager.default.fileExists(atPath: folder + "/Archive.zip") }
            },
            Test(name: "Progress and cancel") { ui in
                let folder = try await ui.openFolder("progress")
                FileClipboard.shared.write([ui.volume + "/large"], isCut: false)
                try await ui.key("v", .command)
                @MainActor func panel() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.title == "File Operations" } }
                try await ui.wait("progress appears", timeout: .seconds(10)) {
                    (panel().flatMap { ui.find("progress.bar", in: $0) } as? NSProgressIndicator)?.doubleValue ?? 0 > 0.1
                }
                await ui.screenshot("panel", of: panel())
                try await ui.click("progress.cancel", in: panel())
                try await ui.wait("progress disappears", timeout: .seconds(20)) { panel() == nil }
                try ui.expect(!OperationCenter.shared.isBusy, "nothing runs")
                try ui.expectEqual(try FileManager.default.contentsOfDirectory(atPath: folder), [], "nothing is left")
            },
            Test(name: "Errors are reported and the rest continues") { ui in
                let folder = try await ui.openFolder("errors", files: ["a.txt": "A", "b.txt": "B"])
                FileClipboard.shared.write([folder + "/gone.txt", folder + "/a.txt", folder + "/lost.txt"], isCut: false)
                try await ui.key("v", .command)
                let sheet = try await ui.sheet()
                await ui.screenshot("report", of: sheet)
                try await ui.click("error.ok", in: sheet)
                try await ui.wait("the other file is copied") { ui.names.contains("a 2.txt") }
            },
        ]
    }
}
#endif
