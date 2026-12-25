#if DEBUG
import AmmoniteCore
import AppKit

/// The selection table of SPEC.md, section 4.4, performed with real events. Every case runs in the
/// list view and in the icon view and has the same expectation in both.
extension UITestRunner {
    private enum Action {
        case click(String, NSEvent.ModifierFlags = [])
        /// Moves by one entry: up and down in the list, left and right in the icon view.
        case arrow(Int, NSEvent.ModifierFlags = [])
        case key(String, NSEvent.ModifierFlags = [])
        case clickEmpty
        /// Drags a rectangle from the empty space next to the first entry to the last one.
        case rectangle(String, String, NSEvent.ModifierFlags = [])
    }

    private static let table: [(name: String, actions: [Action], selected: String)] = [
        ("click", [.click("b"), .click("d")], "d"),
        ("command-click adds", [.click("b"), .click("d", .command)], "bd"),
        ("command-click removes", [.click("b"), .click("d", .command), .click("b", .command)], "d"),
        ("command-click sets the anchor", [.click("b"), .click("d", .command), .click("f", .shift)], "def"),
        ("shift-click down", [.click("b"), .click("e", .shift)], "bcde"),
        ("shift-click keeps the anchor", [.click("c"), .click("f", .shift), .click("a", .shift)], "abc"),
        ("shift-click without an anchor", [.clickEmpty, .click("d", .shift)], "d"),
        ("shift-command-click adds", [.click("a"), .click("d", .command), .click("f", [.shift, .command])], "adef"),
        ("arrow", [.click("c"), .arrow(1)], "d"),
        ("arrow resets the anchor", [.click("c"), .arrow(1), .click("f", .shift)], "def"),
        ("shift-arrow extends", [.click("c"), .arrow(1, .shift), .arrow(1, .shift)], "cde"),
        ("shift-arrow shrinks", [.click("c"), .click("f", .shift), .arrow(-1, .shift)], "cde"),
        ("select all", [.click("c"), .key("a", .command)], "abcdefghij"),
        ("click on empty space", [.click("c"), .clickEmpty], ""),
        ("escape", [.click("c"), .key(UIDriver.Key.escape)], ""),
        ("rectangle", [.click("a"), .rectangle("c", "d")], "cd"),
        ("command-rectangle", [.click("a"), .rectangle("c", "d", .command)], "acd"),
        ("click on one of several", [.key("a", .command), .click("c")], "c"),
    ]

    static var selectionTests: [Test] {
        [ViewMode.list, .icons].map { mode in
            Test(name: "Selection table in \(mode == .list ? "list" : "icon") view") { ui in
                try await ui.openSelectionFolder(mode)
                for (index, testCase) in table.enumerated() {
                    ui.browser.area.handle(.clear)
                    for action in testCase.actions { try await perform(action, ui, mode) }
                    let selected = ui.selectedNames.map { String($0.prefix(1)) }.joined()
                    try ui.expectEqual(selected, testCase.selected, testCase.name)
                    try ui.expectEqual(ui.renderedSelection, testCase.selected, "rendered: " + testCase.name)
                    if [4, 15].contains(index) { await ui.screenshot(testCase.name) }
                }
                NSApp.appearance = NSAppearance(named: .darkAqua)
                try await ui.click("entry.b.txt")
                try await ui.click("entry.e.txt", .shift)
                await ui.screenshot("dark")
            }
        } + [
            Test(name: "Icon view moves by rows") { ui in
                try await ui.openSelectionFolder(.icons)
                let columns = ui.browser.area.selection.columns
                try ui.expect(columns > 1 && columns < 10, "\(columns) columns")
                try await ui.click("entry.b.txt")
                try await ui.key(UIDriver.Key.down)
                let below = Array("abcdefghij")[1 + columns]
                try ui.expectEqual(ui.selectedNames, ["\(below).txt"])
                try await ui.key(UIDriver.Key.up)
                try ui.expectEqual(ui.selectedNames, ["b.txt"])
            },
            Test(name: "Rectangle is drawn while dragging") { ui in
                try await ui.openSelectionFolder(.icons)
                let start = try await ui.emptyPoint(nextTo: "a", .icons)
                let end = ui.center(of: try await ui.element("entry.c.txt"))
                try await ui.drag(from: start, to: end) {
                    try ui.expect(ui.find("selection-rectangle") != nil, "the rectangle is visible")
                    await ui.screenshot("dragging")
                }
                try ui.expect(ui.find("selection-rectangle") == nil, "the rectangle disappears")
            },
        ]
    }

    private static func perform(_ action: Action, _ ui: UIDriver, _ mode: ViewMode) async throws {
        switch action {
        case .click(let name, let modifiers): try await ui.click("entry.\(name).txt", modifiers)
        case .arrow(let offset, let modifiers):
            let keys = mode == .list ? [UIDriver.Key.up, UIDriver.Key.down] : [UIDriver.Key.left, UIDriver.Key.right]
            try await ui.key(keys[offset > 0 ? 1 : 0], modifiers)
        case .key(let key, let modifiers): try await ui.key(key, modifiers)
        case .clickEmpty:
            let view = ui.browser.area.fileView
            try await ui.click(at: view.convert(NSPoint(x: view.visibleRect.midX, y: view.visibleRect.maxY - 8), to: nil))
        case .rectangle(let first, let last, let modifiers):
            let start = try await ui.emptyPoint(nextTo: first, mode)
            var end = ui.center(of: try await ui.element("entry.\(last).txt"))
            if mode == .list { end.x = start.x - 60 }
            try await ui.drag(from: start, to: end, modifiers)
        }
    }
}

extension UIDriver {
    /// Shows a folder with the files a.txt to j.txt.
    fileprivate func openSelectionFolder(_ mode: ViewMode) async throws {
        let folder = (tree as NSString).deletingLastPathComponent + "/selection"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false)
        for name in "abcdefghij" { FileManager.default.createFile(atPath: "\(folder)/\(name).txt", contents: Data("\(name)\n".utf8)) }
        browser.navigate(to: folder)
        try await waitForFolder(folder)
        try await key(mode == .list ? "1" : "2", .command)
        try await wait("all entries are shown") { self.find("entry.j.txt") != nil }
        try await settle()
    }

    /// The selection as the view shows it, independent of the model.
    fileprivate var renderedSelection: String {
        let area = browser.area
        let indexes = area.mode == .list ? Array(area.listView.selectedRowIndexes)
            : area.iconView.selectionIndexPaths.map(\.item).sorted()
        return indexes.map { String(area.selection.order[$0].suffix(5).prefix(1)) }.joined()
    }

    /// A point that hits no name or icon: right of the name in the list, left of the cell's icon in the
    /// icon view.
    fileprivate func emptyPoint(nextTo name: String, _ mode: ViewMode) async throws -> NSPoint {
        let cell = try await element("entry.\(name).txt")
        let frame = cell.convert(cell.bounds, to: nil)
        return mode == .list ? NSPoint(x: frame.maxX - 8, y: frame.midY) : NSPoint(x: frame.minX + 3, y: frame.maxY - 6)
    }
}
#endif
