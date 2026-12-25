import AmmoniteCore
import AppKit

/// The source list with favorites, the user's standard folders and all volumes.
final class SidebarViewController: NSViewController {
    var onOpen: ((String) -> Void)?
    var onEject: ((Volume) -> Void)?
    /// Called with files that are dropped on a folder.
    var onDrop: ((NSDraggingInfo, _ folder: String, _ isMove: Bool) -> Void)?

    fileprivate enum Kind: Equatable {
        case section, hint, favorite, place
        case volume(Volume)
    }

    fileprivate final class Item {
        let kind: Kind
        let title: String
        let path: String?
        let symbol: String
        var children: [Item] = []

        init(_ kind: Kind, title: String, path: String? = nil, symbol: String = "folder") {
            self.kind = kind
            self.title = title
            self.path = path
            self.symbol = symbol
        }
    }

    private let outline = SidebarList()
    private let favorites = Item(.section, title: L("Favorites"))
    private let places = Item(.section, title: L("Places"))
    private let volumes = Item(.section, title: L("Volumes"))
    private var sections: [Item] { [favorites, places, volumes] }
    /// The folder that the window shows.
    var currentPath = "/" { didSet { selectCurrentPath() } }
    /// Marks favorites that are dragged to a different position. Unlike a file URL it means nothing to
    /// other views, where a drop would move the folder itself.
    private static let favoriteType = NSPasteboard.PasteboardType("io.github.ammonite.favorite")

    override func loadView() {
        let column = NSTableColumn(identifier: .init("sidebar"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.floatsGroupRows = false
        outline.rowSizeStyle = .default
        outline.dataSource = self
        outline.delegate = self
        outline.target = self
        outline.action = #selector(openRow)
        outline.registerForDraggedTypes(droppableTypes + [Self.favoriteType])
        outline.menu = NSMenu()
        outline.menu?.delegate = self
        outline.setAccessibilityLabel(L("Sidebar"))
        outline.setAccessibilityIdentifier("sidebar")

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        view = scroll
    }

    override func viewDidLoad() {
        places.children = Self.standardFolders()
        reload()
        outline.expandItem(nil, expandChildren: true)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: Preferences.didChange, object: nil)
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(reloadVolumes), name: name, object: nil)
        }
        reloadVolumes()
    }

    @objc private func reload() {
        favorites.children = Preferences.favorites.paths.map {
            Item(.favorite, title: FileManager.default.displayName(atPath: $0), path: $0)
        }
        if favorites.children.isEmpty { favorites.children = [Item(.hint, title: L("Drag folders here"))] }
        outline.reloadData()
        selectCurrentPath()
    }

    /// Asking a network volume for its name can block, so this happens in the background.
    @objc private func reloadVolumes() {
        Task {
            let mounted = await Task.detached { Volume.mounted() }.value
            volumes.children = mounted.map {
                Item(.volume($0), title: $0.name, path: $0.path, symbol: $0.isEjectable ? "externaldrive" : "internaldrive")
            }
            reload()
        }
    }

    private static func standardFolders() -> [Item] {
        let folders: [(FileManager.SearchPathDirectory, String)] = [
            (.applicationDirectory, "app.dashed"), (.desktopDirectory, "menubar.dock.rectangle"),
            (.documentDirectory, "doc"), (.downloadsDirectory, "arrow.down.circle"),
            (.moviesDirectory, "film"), (.musicDirectory, "music.note"), (.picturesDirectory, "photo"),
        ]
        let home = NSHomeDirectory()
        let items = folders.compactMap { directory, symbol -> Item? in
            let mask: FileManager.SearchPathDomainMask =
                directory == .applicationDirectory ? .localDomainMask : .userDomainMask
            guard let path = FileManager.default.urls(for: directory, in: mask).first?.path else { return nil }
            return Item(.place, title: FileManager.default.displayName(atPath: path), path: path, symbol: symbol)
        }
        return [Item(.place, title: (home as NSString).lastPathComponent, path: home, symbol: "house")] + items
    }

    private func item(atRow row: Int) -> Item? { row < 0 ? nil : outline.item(atRow: row) as? Item }

    private func selectCurrentPath() {
        guard isViewLoaded else { return }
        let row = (0..<outline.numberOfRows).first { item(atRow: $0)?.path == currentPath }
        outline.selectRowIndexes(row.map { [$0] } ?? [], byExtendingSelection: false)
    }

    /// Called for a click and for Return.
    @objc private func openRow() {
        let row = outline.clickedRow >= 0 ? outline.clickedRow : outline.selectedRow
        if let path = item(atRow: row)?.path { onOpen?(path) }
    }

    @objc fileprivate func ejectRow(_ sender: NSButton) {
        if case .volume(let volume)? = item(atRow: outline.row(for: sender))?.kind { onEject?(volume) }
    }
}

extension SidebarViewController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let item = item(atRow: outline.clickedRow), item.path != nil else { return }
        func add(_ title: String, _ action: Selector) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.representedObject = item
        }
        add(L("Open"), #selector(openFromMenu))
        add(L("Open in New Tab"), #selector(openInTab))
        if item.kind == .favorite { add(L("Remove from Favorites"), #selector(removeFromMenu)) }
        if case .volume(let volume) = item.kind, volume.isEjectable { add(L("Eject “%@”", volume.name), #selector(ejectFromMenu)) }
    }

    @objc private func openFromMenu(_ sender: NSMenuItem) { onOpen?((sender.representedObject as! Item).path!) }

    @objc private func openInTab(_ sender: NSMenuItem) {
        AppDelegate.shared.openTab(at: (sender.representedObject as! Item).path!, in: view.window)
    }

    @objc private func removeFromMenu(_ sender: NSMenuItem) {
        Preferences.favorites.remove((sender.representedObject as! Item).path!)
    }

    @objc private func ejectFromMenu(_ sender: NSMenuItem) {
        if case .volume(let volume) = (sender.representedObject as! Item).kind { onEject?(volume) }
    }
}

extension SidebarViewController: NSOutlineViewDataSource {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Item)?.children.count ?? sections.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? Item)?.children[index] ?? sections[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? Item)?.kind == .section
    }

    // MARK: Drag and drop

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> (any NSPasteboardWriting)? {
        guard let item = item as? Item, item.kind == .favorite, let path = item.path else { return nil }
        let entry = NSPasteboardItem()
        entry.setString(path, forType: Self.favoriteType)
        return entry
    }

    private func draggedFavorite(_ info: NSDraggingInfo) -> String? {
        info.draggingPasteboard.string(forType: Self.favoriteType)
    }

    func outlineView(
        _ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo, proposedItem item: Any?,
        proposedChildIndex index: Int
    ) -> NSDragOperation {
        guard let item = item as? Item else { return [] }
        let isOnFolder = index == NSOutlineViewDropOnItemIndex && item.path != nil
        if draggedFavorite(info) != nil {
            guard let position = favoritePosition(item, index) else { return [] }
            outlineView.setDropItem(favorites, dropChildIndex: position)
            return .move
        }
        if isOnFolder, let path = item.path { return info.operation(onto: path) }
        // Dropping folders between the favorites adds them to the list and leaves them where they are.
        guard let position = favoritePosition(item, index), !info.paths.isEmpty,
              info.paths.allSatisfy({ DirectoryReader.entry($0)?.isFolder == true }) else { return [] }
        outlineView.setDropItem(favorites, dropChildIndex: position)
        let mask = info.draggingSourceOperationMask
        return mask.contains(.link) ? .link : mask.contains(.generic) ? .generic : .copy
    }

    /// Where a drop inserts something into the favorites, or `nil` when it aims at something else.
    private func favoritePosition(_ item: Item, _ index: Int) -> Int? {
        let count = Preferences.favorites.paths.count
        if item === favorites { return index < 0 ? count : min(index, count) }
        if item.kind == .hint { return 0 }
        return favorites.children.firstIndex { $0 === item }
    }

    func outlineView(
        _ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo, item: Any?, childIndex index: Int
    ) -> Bool {
        guard let item = item as? Item else { return false }
        if draggedFavorite(info) == nil, index == NSOutlineViewDropOnItemIndex, let path = item.path {
            let operation = info.operation(onto: path)
            if !operation.isEmpty { onDrop?(info, path, operation != .copy) }
            return !operation.isEmpty
        }
        guard let position = favoritePosition(item, index) else { return false }
        Preferences.favorites.insert(draggedFavorite(info).map { [$0] } ?? info.paths, at: position)
        return true
    }

    /// Dragging a favorite out of the sidebar removes it from the list.
    func outlineView(
        _ outlineView: NSOutlineView, draggingSession session: NSDraggingSession, endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        guard operation.isEmpty, let window = view.window,
              !window.convertToScreen(view.convert(view.bounds, to: nil)).contains(screenPoint),
              let path = session.draggingPasteboard.string(forType: Self.favoriteType) else { return }
        Preferences.favorites.remove(path)
    }
}

extension SidebarViewController: NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        (item as? Item)?.kind == .section
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        (item as? Item)?.path != nil
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        (item as? Item).map { SidebarCell($0, target: self) }
    }
}

private final class SidebarList: NSOutlineView {
    override func keyDown(with event: NSEvent) {
        if event.specialKey == .carriageReturn || event.specialKey == .enter { sendAction(action, to: target) } else { super.keyDown(with: event) }
    }
}

/// Icon, name and, for volumes, the eject button.
private final class SidebarCell: NSTableCellView {
    init(_ item: SidebarViewController.Item, target: SidebarViewController) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: item.title)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        // The list sets the font and the color of this field.
        if item.kind != .hint { textField = label }
        var constraints = [label.centerYAnchor.constraint(equalTo: centerYAnchor)]
        var trailing = trailingAnchor
        if case .volume(let volume) = item.kind, volume.isEjectable {
            let title = L("Eject “%@”", volume.name)
            let button = NSButton(
                image: NSImage(systemSymbolName: "eject.fill", accessibilityDescription: title)!, target: target,
                action: #selector(SidebarViewController.ejectRow)
            )
            button.isBordered = false
            button.controlSize = .small
            button.toolTip = title
            button.describe("sidebar.eject." + volume.path, label: title)
            button.translatesAutoresizingMaskIntoConstraints = false
            addSubview(button)
            constraints += [
                button.centerYAnchor.constraint(equalTo: centerYAnchor),
                button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
                button.widthAnchor.constraint(equalToConstant: 16),
            ]
            trailing = button.leadingAnchor
        }
        constraints.append(label.trailingAnchor.constraint(equalTo: trailing, constant: -4))
        if let path = item.path {
            let icon = NSImageView(image: NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil) ?? NSImage())
            icon.hideFromAccessibility()
            icon.translatesAutoresizingMaskIntoConstraints = false
            addSubview(icon)
            imageView = icon
            constraints += [
                icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
                icon.centerYAnchor.constraint(equalTo: centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 18),
                label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            ]
            toolTip = path
            // The same folder can be a favorite as well.
            setAccessibilityIdentifier((item.kind == .favorite ? "favorite." : "sidebar.") + path)
        } else {
            constraints.append(label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2))
            if item.kind == .hint {
                label.textColor = .secondaryLabelColor
                label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            }
        }
        NSLayoutConstraint.activate(constraints)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }
}
