import AppKit

/// The source list with the user's standard folders.
final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    var onOpen: ((String) -> Void)?

    final class Item {
        let title: String
        let path: String?
        let symbol: String
        var children: [Item] = []

        init(title: String, path: String? = nil, symbol: String = "folder") {
            self.title = title
            self.path = path
            self.symbol = symbol
        }
    }

    private let outline = NSOutlineView()
    private var sections: [Item] = []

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
        outline.action = #selector(openClickedRow)
        outline.setAccessibilityLabel(L("Sidebar"))
        outline.setAccessibilityIdentifier("sidebar")

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        view = scroll
    }

    override func viewDidLoad() {
        reload()
    }

    private func reload() {
        let places = Item(title: L("Places"))
        places.children = Self.standardFolders()
        sections = [places]
        outline.reloadData()
        outline.expandItem(nil, expandChildren: true)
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
            return Item(title: FileManager.default.displayName(atPath: path), path: path, symbol: symbol)
        }
        return [Item(title: (home as NSString).lastPathComponent, path: home, symbol: "house")] + items
    }

    @objc private func openClickedRow() {
        guard let path = (outline.item(atRow: outline.clickedRow) as? Item)?.path else { return }
        onOpen?(path)
    }

    // MARK: Outline view

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Item)?.children.count ?? sections.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? Item)?.children[index] ?? sections[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? Item)?.path == nil
    }

    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        (item as? Item)?.path == nil
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        (item as? Item)?.path != nil
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let item = item as? Item else { return nil }
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: item.title)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        var constraints = [
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
        ]
        if let path = item.path {
            let icon = NSImageView(image: NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil) ?? NSImage())
            icon.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(icon)
            cell.imageView = icon
            constraints += [
                icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 18),
                label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            ]
            cell.setAccessibilityIdentifier("sidebar." + path)
        } else {
            constraints.append(label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2))
        }
        NSLayoutConstraint.activate(constraints)
        return cell
    }
}
