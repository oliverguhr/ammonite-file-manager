import AmmoniteCore
import AppKit

/// The settings that apply to the whole app. Changes take effect immediately.
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private let view = popUp([L("List"), L("Icons")], "settings.view")
    private let sort = popUp(ListView.Column.allCases.map(\.title), "settings.sort")
    private let order = popUp([L("Ascending"), L("Descending")], "settings.order")
    private let foldersFirst = NSButton(checkboxWithTitle: L("Show folders before files"), target: nil, action: nil)
    private let showHidden = NSButton(checkboxWithTitle: L("Show hidden files"), target: nil, action: nil)
    private let returnKey = popUp([L("Renames the selected item"), L("Opens the selected items")], "settings.return")

    private init() {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        super.init(window: window)
        window.title = L("Settings")
        window.isRestorable = false
        window.tabbingMode = .disallowed
        foldersFirst.setAccessibilityIdentifier("settings.folders-first")
        showHidden.setAccessibilityIdentifier("settings.show-hidden")

        let hint = NSTextField(wrappingLabelWithString: L("Folders whose view you have changed keep their own settings."))
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 260
        let grid = NSGridView(views: [
            [label(L("Default view:"), for: view), view],
            [label(L("Sort by:"), for: sort), sort],
            [label(L("Order:"), for: order), order],
            [NSGridCell.emptyContentView, hint],
            [NSGridCell.emptyContentView, foldersFirst],
            [NSGridCell.emptyContentView, showHidden],
            [label(L("Return key:"), for: returnKey), returnKey],
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        for row in [4, 6] { grid.row(at: row).topPadding = 8 }
        grid.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 30),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -30),
        ])
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.center()
        for control in [view, sort, order, foldersFirst, showHidden, returnKey] as [NSControl] {
            control.target = self
            control.action = #selector(save)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(show), name: Preferences.didChange, object: nil)
        show()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    private static func popUp(_ titles: [String], _ identifier: String) -> NSPopUpButton {
        let button = NSPopUpButton()
        button.addItems(withTitles: titles)
        button.setAccessibilityIdentifier(identifier)
        return button
    }

    private func label(_ text: String, for control: NSControl) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        control.setAccessibilityTitleUIElement(label)
        return label
    }

    @objc private func show() {
        let standard = Preferences.viewSettings.standard
        view.selectItem(at: standard.mode == .list ? 0 : 1)
        sort.selectItem(at: ListView.Column.allCases.firstIndex { $0.sortKey == standard.sortKey }!)
        order.selectItem(at: standard.ascending ? 0 : 1)
        foldersFirst.state = Preferences.foldersFirst ? .on : .off
        showHidden.state = Preferences.showHidden ? .on : .off
        returnKey.selectItem(at: Preferences.returnRenames ? 0 : 1)
    }

    @objc private func save(_ sender: NSControl) {
        switch sender {
        case foldersFirst: Preferences.foldersFirst = foldersFirst.state == .on
        case showHidden: Preferences.showHidden = showHidden.state == .on
        case returnKey: Preferences.returnRenames = returnKey.indexOfSelectedItem == 0
        default:
            var standard = Preferences.standardView
            standard.mode = view.indexOfSelectedItem == 0 ? .list : .icons
            standard.sortKey = ListView.Column.allCases[sort.indexOfSelectedItem].sortKey
            standard.ascending = order.indexOfSelectedItem == 0
            Preferences.standardView = standard
        }
    }
}
