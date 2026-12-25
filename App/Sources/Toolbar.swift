import AppKit

extension NSToolbarItem.Identifier {
    static let back = Self("back")
    static let forward = Self("forward")
    static let view = Self("view")
    static let filter = Self("filter")
}

extension BrowserWindowController: NSToolbarDelegate, NSToolbarItemValidation {
    func configureToolbar() {
        let toolbar = NSToolbar(identifier: "browser")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.allowsDisplayModeCustomization = false
        window?.toolbarStyle = .unified
        window?.toolbar = toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, .back, .forward, .flexibleSpace, .view, .filter]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch identifier {
        case .back: button(identifier, L("Back"), "chevron.backward", #selector(goBack))
        case .forward: button(identifier, L("Forward"), "chevron.forward", #selector(goForward))
        case .view: makeViewSwitch()
        case .filter: makeFilterItem()
        default: nil
        }
    }

    private func item<Item: NSToolbarItem>(_ identifier: NSToolbarItem.Identifier) -> Item? {
        window?.toolbar?.items.first { $0.itemIdentifier == identifier } as? Item
    }

    var viewSwitch: NSToolbarItemGroup? { item(.view) }
    var searchItem: NSSearchToolbarItem? { item(.filter) }
    var searchField: NSSearchField? { searchItem?.searchField }

    private func makeViewSwitch() -> NSToolbarItem {
        let labels = [L("List"), L("Icons")]
        let images = zip(["list.bullet", "square.grid.2x2"], labels).map {
            NSImage(systemSymbolName: $0, accessibilityDescription: $1)!
        }
        let group = NSToolbarItemGroup(
            itemIdentifier: .view, images: images, selectionMode: .selectOne, labels: labels, target: self,
            action: #selector(switchView)
        )
        group.label = L("View")
        group.toolTip = L("Show the folder as a list or as icons")
        return group
    }

    private func makeFilterItem() -> NSToolbarItem {
        let item = NSSearchToolbarItem(itemIdentifier: .filter)
        item.label = L("Filter")
        item.preferredWidthForSearchField = 180
        item.searchField.placeholderString = L("Filter")
        item.searchField.delegate = self
        item.searchField.setAccessibilityLabel(L("Filter this folder"))
        item.searchField.setAccessibilityIdentifier("filter")
        return item
    }

    private func button(
        _ identifier: NSToolbarItem.Identifier, _ label: String, _ symbol: String, _ action: Selector
    ) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = label
        item.toolTip = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item.isBordered = true
        item.isNavigational = true
        item.target = self
        item.action = action
        return item
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        isEnabled(item.action)
    }
}

extension BrowserWindowController: NSSearchFieldDelegate {
    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        setFilter(field.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(cancelOperation):
            searchField?.stringValue = ""
            setFilter("")
            focusFileView()
        case #selector(insertNewline), #selector(moveDown):
            // The filter stays active and the keyboard moves on to the results.
            focusFileView()
        default: return false
        }
        return true
    }
}
