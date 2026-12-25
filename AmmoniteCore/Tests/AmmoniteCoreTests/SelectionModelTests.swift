import Testing
@testable import AmmoniteCore

/// One case of the selection table in SPEC.md, section 4.4. The entries are called "a" to "j".
struct SelectionCase: CustomTestStringConvertible, Sendable {
    enum Step: Sendable {
        case click(String), commandClick(String), shiftClick(String), shiftCommandClick(String)
        case arrow(Int), shiftArrow(Int)
        case selectAll, clear
        case rectangle(String), commandRectangle(String)
    }

    let testDescription: String
    let steps: [Step]
    /// The letters of the selected entries.
    let selected: String
    let anchor: String?

    init(_ description: String, _ steps: [Step], selects selected: String, anchor: String?) {
        testDescription = description
        self.steps = steps
        self.selected = selected
        self.anchor = anchor
    }

    static let table: [SelectionCase] = [
        .init("Click selects exactly one entry", [.click("b"), .click("d")], selects: "d", anchor: "d"),
        .init("Click replaces a larger selection", [.selectAll, .click("c")], selects: "c", anchor: "c"),

        .init("Command-click adds and sets the anchor", [.click("b"), .commandClick("d")], selects: "bd", anchor: "d"),
        .init("Command-click removes and sets the anchor",
              [.click("b"), .commandClick("d"), .commandClick("b")], selects: "d", anchor: "b"),
        .init("Shift-click starts at the anchor of a Command-click",
              [.click("b"), .commandClick("d"), .shiftClick("f")], selects: "def", anchor: "d"),

        .init("Shift-click selects the range down", [.click("b"), .shiftClick("e")], selects: "bcde", anchor: "b"),
        .init("Shift-click selects the range up", [.click("e"), .shiftClick("b")], selects: "bcde", anchor: "e"),
        .init("Shift-click keeps the anchor", [.click("c"), .shiftClick("f"), .shiftClick("a")], selects: "abc", anchor: "c"),
        .init("Shift-click replaces the previous selection",
              [.click("h"), .commandClick("b"), .shiftClick("d")], selects: "bcd", anchor: "b"),
        .init("Shift-click without an anchor is a click", [.shiftClick("d")], selects: "d", anchor: "d"),
        .init("Shift-click after clearing is a click", [.click("a"), .clear, .shiftClick("d")], selects: "d", anchor: "d"),

        .init("Shift-Command-click adds the range",
              [.click("a"), .commandClick("d"), .shiftCommandClick("f")], selects: "adef", anchor: "d"),
        .init("Shift-Command-click keeps the anchor",
              [.click("e"), .shiftCommandClick("g"), .shiftCommandClick("c")], selects: "cdefg", anchor: "e"),
        .init("Shift-Command-click without an anchor is a Command-click",
              [.shiftCommandClick("d")], selects: "d", anchor: "d"),

        .init("Arrow moves the selection and the anchor", [.click("c"), .arrow(1)], selects: "d", anchor: "d"),
        .init("Arrow moves back", [.click("c"), .arrow(-1)], selects: "b", anchor: "b"),
        .init("Arrow stops at the end", [.click("j"), .arrow(1)], selects: "j", anchor: "j"),
        .init("Arrow stops at the start", [.click("a"), .arrow(-1)], selects: "a", anchor: "a"),
        .init("Arrow reduces a range to the entry after its moving end",
              [.click("b"), .shiftClick("d"), .arrow(1)], selects: "e", anchor: "e"),
        .init("Arrow forward without a selection starts at the first entry", [.arrow(1)], selects: "a", anchor: "a"),
        .init("Arrow back without a selection starts at the last entry", [.arrow(-1)], selects: "j", anchor: "j"),

        .init("Shift-arrow extends", [.click("c"), .shiftArrow(1), .shiftArrow(1)], selects: "cde", anchor: "c"),
        .init("Shift-arrow shrinks", [.click("c"), .shiftClick("f"), .shiftArrow(-1)], selects: "cde", anchor: "c"),
        .init("Shift-arrow crosses the anchor",
              [.click("c"), .shiftArrow(1), .shiftArrow(-1), .shiftArrow(-1)], selects: "bc", anchor: "c"),
        .init("Shift-arrow without a selection selects one entry", [.shiftArrow(1)], selects: "a", anchor: "a"),

        .init("Select All selects everything", [.selectAll], selects: "abcdefghij", anchor: "a"),
        .init("Select All keeps the anchor", [.click("c"), .selectAll, .shiftClick("d")], selects: "cd", anchor: "c"),

        .init("Clear removes the selection and the anchor", [.click("a"), .shiftClick("c"), .clear], selects: "", anchor: nil),

        .init("Rectangle selects the entries it touches", [.click("a"), .rectangle("cde")], selects: "cde", anchor: "c"),
        .init("Rectangle over nothing clears", [.click("a"), .rectangle("")], selects: "", anchor: nil),
        .init("Command-rectangle adds to the selection",
              [.click("a"), .commandRectangle("cde")], selects: "acde", anchor: "c"),
    ]
}

@Suite struct SelectionModelTests {
    /// Both views use the same model and differ only in the number of entries per row.
    enum View: CaseIterable, Sendable { case list, icon }

    private static let order = "abcdefghij".map(String.init)

    @Test(arguments: SelectionCase.table, View.allCases)
    func behavesLikeTheTable(_ testCase: SelectionCase, in view: View) {
        var model = SelectionModel(order: Self.order, columns: view == .list ? 1 : 4)
        for step in testCase.steps { model.handle(input(for: step, in: view)) }
        #expect(model.selectedInOrder.joined() == testCase.selected)
        #expect(model.anchor == testCase.anchor)
    }

    /// Translates a step into what the view sends: moving by one entry is up and down in the list,
    /// but left and right in the icon view.
    private func input(for step: SelectionCase.Step, in view: View) -> SelectionModel.Input {
        func direction(_ offset: Int) -> SelectionModel.Direction {
            switch view {
            case .list: offset > 0 ? .down : .up
            case .icon: offset > 0 ? .next : .previous
            }
        }
        return switch step {
        case .click(let id): .click(id)
        case .commandClick(let id): .click(id, toggling: true)
        case .shiftClick(let id): .click(id, extending: true)
        case .shiftCommandClick(let id): .click(id, toggling: true, extending: true)
        case .arrow(let offset): .arrow(direction(offset))
        case .shiftArrow(let offset): .arrow(direction(offset), extending: true)
        case .selectAll: .selectAll
        case .clear: .clear
        case .rectangle(let ids): .rectangle(ids.map(String.init))
        case .commandRectangle(let ids): .rectangle(ids.map(String.init), adding: true)
        }
    }

    // Four columns: abcd / efgh / ij
    @Test(arguments: [
        ("b", SelectionModel.Direction.down, "f"), ("f", .up, "b"), ("b", .up, "b"),
        ("f", .down, "j"), ("h", .down, "j"), ("i", .down, "i"), ("j", .up, "f"),
    ])
    func movesByRowsInTheIconView(start: String, direction: SelectionModel.Direction, expected: String) {
        var model = SelectionModel(order: Self.order, columns: 4)
        model.handle(.click(start))
        model.handle(.arrow(direction))
        #expect(model.selected == [expected])
    }

    @Test func extendsByRowsInReadingOrder() {
        var model = SelectionModel(order: Self.order, columns: 4)
        model.handle(.click("b"))
        model.handle(.arrow(.down, extending: true))
        #expect(model.selectedInOrder.joined() == "bcdef")
    }

    @Test func keepsTheSelectionWhenTheOrderChanges() {
        var model = SelectionModel(order: Self.order)
        model.handle(.click("b"))
        model.handle(.click("d", extending: true))
        model.setOrder(["d", "x", "b", "a"])
        #expect(model.selectedInOrder == ["d", "b"])
        #expect(model.anchor == "b")
        model.setOrder(["d", "a"])
        #expect(model.anchor == nil)
        model.handle(.click("a", extending: true))
        #expect(model.selected == ["a"], "without an anchor it is a plain click")
    }

    @Test func ignoresUnknownEntriesAndEmptyFolders() {
        var model = SelectionModel()
        model.handle(.arrow(.next))
        model.handle(.selectAll)
        model.handle(.click("a"))
        #expect(model.selected.isEmpty)
        #expect(model.anchor == nil)
    }
}
