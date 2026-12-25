import AppKit

/// Builds the menu bar. Actions travel along the responder chain.
enum MainMenu {
    private enum Key {
        static let up = String(UnicodeScalar(NSUpArrowFunctionKey)!)
        static let down = String(UnicodeScalar(NSDownArrowFunctionKey)!)
        static let backspace = "\u{8}"
    }

    static func make() -> NSMenu {
        let menu = NSMenu()
        for submenu in [appMenu(), fileMenu(), editMenu(), viewMenu(), goMenu(), windowMenu()] {
            menu.addSubmenu(submenu)
        }
        return menu
    }

    private static func appMenu() -> NSMenu {
        let menu = NSMenu(title: "Ammonite")
        menu.add(L("About Ammonite"), #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        menu.addItem(.separator())
        menu.add(L("Settings…"), #selector(AppDelegate.showSettings(_:)), ",")
        menu.addItem(.separator())
        let services = NSMenuItem(title: L("Services"), action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: L("Services"))
        NSApp.servicesMenu = services.submenu
        menu.addItem(services)
        menu.addItem(.separator())
        menu.add(L("Hide Ammonite"), #selector(NSApplication.hide(_:)), "h")
        menu.add(L("Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        menu.add(L("Show All"), #selector(NSApplication.unhideAllApplications(_:)))
        menu.addItem(.separator())
        menu.add(L("Quit Ammonite"), #selector(NSApplication.terminate(_:)), "q")
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: L("File"))
        menu.add(L("New Window"), #selector(AppDelegate.newWindow(_:)), "n")
        menu.add(L("New Tab"), #selector(AppDelegate.newTab(_:)), "t")
        menu.add(L("New Folder"), #selector(BrowserWindowController.newFolder(_:)), "n", [.command, .shift])
        menu.addItem(.separator())
        menu.add(L("Open"), #selector(BrowserWindowController.openSelection(_:)), Key.down)
        menu.addAlternativeShortcut("o")
        menu.addSubmenu(OpenWithMenu.make())
        menu.add(L("Show Package Contents"), #selector(BrowserWindowController.showPackageContents(_:)))
        menu.add(L("Quick Look"), #selector(BrowserWindowController.toggleQuickLook(_:)), "y")
        menu.add(L("Get Info"), #selector(BrowserWindowController.showInfo(_:)), "i")
        menu.add(L("Share…"), #selector(BrowserWindowController.shareSelection(_:)))
        menu.add(L("Show in Finder"), #selector(BrowserWindowController.showInFinder(_:)), "r")
        menu.add(L("Open in Terminal"), #selector(BrowserWindowController.openInTerminal(_:)))
        menu.addItem(.separator())
        menu.add(L("Rename"), #selector(BrowserWindowController.renameSelection(_:)))
        menu.add(L("Duplicate"), #selector(BrowserWindowController.duplicateSelection(_:)), "d")
        menu.add(L("Make Alias"), #selector(BrowserWindowController.makeAlias(_:)), "a", [.command, .control])
        menu.add(L("Compress"), #selector(BrowserWindowController.compressSelection(_:)))
        menu.addItem(.separator())
        menu.add(L("Move to Trash"), #selector(BrowserWindowController.moveToTrash(_:)), Key.backspace)
        menu.addItem(.separator())
        menu.add(L("Cancel File Operations"), #selector(AppDelegate.cancelOperations(_:)), ".")
        menu.addItem(.separator())
        menu.add(L("Add to Favorites"), #selector(BrowserWindowController.toggleFavorite(_:)), "t", [.command, .control])
        menu.add(L("Eject"), #selector(BrowserWindowController.ejectVolume(_:)), "e")
        menu.addItem(.separator())
        menu.add(L("Close"), #selector(NSWindow.performClose(_:)), "w")
        menu.add(L("Close All Tabs"), #selector(BrowserWindowController.closeAllTabs(_:)), "w", [.command, .shift])
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: L("Edit"))
        menu.add(L("Undo"), Selector(("undo:")), "z")
        menu.add(L("Redo"), Selector(("redo:")), "z", [.command, .shift])
        menu.addItem(.separator())
        menu.add(L("Cut"), #selector(NSText.cut(_:)), "x")
        menu.add(L("Copy"), #selector(NSText.copy(_:)), "c")
        menu.add(L("Copy Path"), #selector(BrowserWindowController.copyPath(_:)), "c", [.command, .option])
        menu.add(L("Paste"), #selector(NSText.paste(_:)), "v")
        menu.add(L("Move Items Here"), #selector(BrowserWindowController.moveItemsHere(_:)), "v", [.command, .option])
        menu.add(L("Select All"), #selector(NSResponder.selectAll(_:)), "a")
        menu.addItem(.separator())
        menu.add(L("Filter…"), #selector(BrowserWindowController.findInFolder(_:)), "f")
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu(title: L("View"))
        menu.add(L("as List"), #selector(BrowserWindowController.showList(_:)), "1")
        menu.add(L("as Icons"), #selector(BrowserWindowController.showIcons(_:)), "2")
        menu.addItem(.separator())
        menu.addSubmenu(sortMenu())
        menu.addSubmenu(ListView.columnsMenu())
        menu.add(L("Larger Icons"), #selector(BrowserWindowController.enlargeIcons(_:)), "+")
        menu.add(L("Smaller Icons"), #selector(BrowserWindowController.shrinkIcons(_:)), "-")
        menu.addItem(.separator())
        menu.add(L("Show Hidden Files"), #selector(BrowserWindowController.toggleHiddenFiles(_:)), ".", [.command, .shift])
        menu.addItem(.separator())
        menu.add(L("Show Sidebar"), #selector(NSSplitViewController.toggleSidebar(_:)), "s", [.command, .control])
        menu.add(L("Enter Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        return menu
    }

    private static func sortMenu() -> NSMenu {
        let menu = NSMenu(title: L("Sort By"))
        for column in ListView.Column.allCases {
            let item = menu.add(column.title, #selector(BrowserWindowController.sortByMenuItem(_:)))
            item.representedObject = column.rawValue
        }
        menu.addItem(.separator())
        menu.add(L("Folders First"), #selector(BrowserWindowController.toggleFoldersFirst(_:)))
        return menu
    }

    private static func goMenu() -> NSMenu {
        let menu = NSMenu(title: L("Go"))
        menu.add(L("Back"), #selector(BrowserWindowController.goBack(_:)), "[")
        menu.add(L("Forward"), #selector(BrowserWindowController.goForward(_:)), "]")
        menu.add(L("Enclosing Folder"), #selector(BrowserWindowController.goUp(_:)), Key.up)
        menu.addItem(.separator())
        menu.add(L("Home"), #selector(BrowserWindowController.goHome(_:)), "h", [.command, .shift])
        menu.addItem(.separator())
        menu.add(L("Edit Path…"), #selector(BrowserWindowController.editPath(_:)), "l")
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: L("Window"))
        menu.add(L("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m")
        menu.add(L("Zoom"), #selector(NSWindow.performZoom(_:)))
        menu.addItem(.separator())
        menu.add(L("Bring All to Front"), #selector(NSApplication.arrangeInFront(_:)))
        NSApp.windowsMenu = menu
        return menu
    }
}

extension NSMenu {
    @discardableResult
    func add(
        _ title: String, _ action: Selector?, _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = addItem(withTitle: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }

    @discardableResult
    func addSubmenu(_ submenu: NSMenu) -> NSMenuItem {
        let item = addItem(withTitle: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    /// Gives the last item a second, invisible keyboard shortcut.
    func addAlternativeShortcut(_ key: String, _ modifiers: NSEvent.ModifierFlags = .command) {
        guard let last = items.last else { return }
        let item = add(last.title, last.action, key, modifiers)
        item.isHidden = true
        item.allowsKeyEquivalentWhenHidden = true
    }
}
