import AmmoniteCore
import AppKit

/// The list view: columns and folders that can be expanded in place.
final class ListView: NSOutlineView, FileView {
    unowned let area: FileAreaController
    private var isSyncing = false

    enum Column: String, CaseIterable {
        case name, modified, size, kind

        var title: String {
            switch self {
            case .name: L("Name")
            case .modified: L("Date Modified")
            case .size: L("Size")
            case .kind: L("Kind")
            }
        }
        var width: CGFloat { switch self { case .name: 240; case .modified: 170; case .size: 90; case .kind: 160 } }
        var sortKey: SortKey { SortKey(rawValue: rawValue)! }
    }

    init(area: FileAreaController) {
        self.area = area
        super.init(frame: .zero)
        for column in Column.allCases {
            let tableColumn = NSTableColumn(identifier: .init(column.rawValue))
            tableColumn.title = column.title
            tableColumn.width = column.width
            tableColumn.minWidth = column == .name ? 140 : 60
            tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: column.rawValue, ascending: true)
            if column == .size { tableColumn.headerCell.alignment = .right }
            addTableColumn(tableColumn)
        }
        headerView?.menu = Self.columnsMenu()
        outlineTableColumn = tableColumns[0]
        style = .fullWidth
        rowHeight = 24
        usesAlternatingRowBackgroundColors = true
        allowsMultipleSelection = true
        allowsTypeSelect = false
        columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        autoresizesOutlineColumn = false
        dataSource = self
        delegate = self
        setAccessibilityLabel(L("Files"))
        setAccessibilityIdentifier("list")
        // Restores order, width and visibility of the columns.
        autosaveName = "list"
        autosaveTableColumns = !LaunchOptions.current.isTesting
        registerForDraggedTypes(droppableTypes)
    }

    /// Shows or hides the optional columns; the name is always visible.
    static func columnsMenu() -> NSMenu {
        let menu = NSMenu(title: L("Columns"))
        for column in Column.allCases.dropFirst() {
            let item = menu.addItem(
                withTitle: column.title, action: #selector(BrowserWindowController.toggleColumn(_:)), keyEquivalent: ""
            )
            item.representedObject = column.rawValue
        }
        return menu
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    // MARK: Input

    /// The list takes the clicks on icons and rows, because these ignore the click that activates a window.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSImageView || hit is NSTableRowView ? self : hit
    }

    override func mouseDown(with event: NSEvent) { area.mouseDown(with: event, in: self) }

    override func menu(for event: NSEvent) -> NSMenu? { area.contextMenu(for: event, in: self) }

    override func keyDown(with event: NSEvent) {
        if !area.keyDown(with: event) { super.keyDown(with: event) }
    }

    // MARK: Dropping files

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        area.drops.update(sender, in: self, area: area)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { area.drops.end() }

    override func draggingEnded(_ sender: NSDraggingInfo) { area.drops.end() }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        area.drops.perform(sender, in: self, area: area)
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {}

    // MARK: FileView

    private func node(atRow row: Int) -> FileNode? { row < 0 ? nil : item(atRow: row) as? FileNode }

    func entry(at point: NSPoint) -> FileEntry.ID? { node(atRow: row(at: point))?.entry.id }

    func isOnContent(_ point: NSPoint, of id: FileEntry.ID) -> Bool {
        guard let cell = cell(for: id) as? NameCell else { return false }
        return cell.contentFrame.contains(cell.convert(point, from: self))
    }

    func entries(in rect: NSRect) -> [FileEntry.ID] {
        // The rectangle can reach beyond the rows on either side, which still counts as touching them.
        let full = NSRect(x: 0, y: rect.minY, width: bounds.width, height: max(rect.height, 1))
        let range = rows(in: full)
        return (range.location..<NSMaxRange(range)).compactMap { node(atRow: $0)?.entry.id }
    }

    func cell(for id: FileEntry.ID) -> FileCell? {
        guard let node = area.folder.node(id) else { return nil }
        let row = row(forItem: node)
        guard row >= 0 else { return nil }
        return view(atColumn: column(withIdentifier: .init("name")), row: row, makeIfNecessary: false) as? NameCell
    }

    /// Lets the name column give way when a scroll bar appears, unless the columns were wider before.
    override func resize(withOldSuperviewSize oldSize: NSSize) {
        let fitted = frame.width <= oldSize.width + 1
        super.resize(withOldSuperviewSize: oldSize)
        let excess = frame.width - (superview?.bounds.width ?? frame.width)
        let name = tableColumns.first { $0.identifier.rawValue == Column.name.rawValue }
        if fitted, excess > 0, let name { name.width = max(name.width - excess, name.minWidth) }
    }

    func reloadEntries() {
        isSyncing = true
        reloadData()
        for node in area.folder.visible where node.isExpanded { expandItem(node) }
        isSyncing = false
        renderSelection()
    }

    func renderSelection() {
        isSyncing = true
        let positions = area.selection.selected.compactMap(area.selection.position).sorted()
        var rows = IndexSet()
        for position in positions where position < numberOfRows { rows.insert(position) }
        selectRowIndexes(rows, byExtendingSelection: false)
        isSyncing = false
    }

    func frame(of id: FileEntry.ID) -> NSRect? { area.selection.position(of: id).map(rect(ofRow:)) }

    func scrollToEntry(_ id: FileEntry.ID) {
        if let position = area.selection.position(of: id) { scrollRowToVisible(position) }
    }

    func expandOrCollapse(_ node: FileNode, expand: Bool) {
        if expand { expandItem(node) } else { collapseItem(node) }
    }
}

extension ListView: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? FileNode)?.children.count ?? area.folder.roots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? FileNode)?.children[index] ?? area.folder.roots[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? FileNode)?.entry.isFolder ?? false
    }

    func outlineViewItemWillExpand(_ notification: Notification) {
        guard !isSyncing, let node = notification.userInfo?["NSObject"] as? FileNode else { return }
        area.expand(node)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !isSyncing, let node = notification.userInfo?["NSObject"] as? FileNode else { return }
        area.collapse(node)
    }

    /// Assistive technologies can change the selection directly.
    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncing else { return }
        area.selectFromAccessibility(selectedRowIndexes.compactMap { node(atRow: $0)?.entry.id })
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard !isSyncing, let descriptor = sortDescriptors.first, let key = descriptor.key else { return }
        area.onSort?(SortKey(rawValue: key)!, descriptor.ascending)
    }

    func showSortOrder(_ options: ListingOptions) {
        let descriptor = NSSortDescriptor(key: options.sortKey.rawValue, ascending: options.ascending)
        guard sortDescriptors != [descriptor] else { return }
        isSyncing = true
        sortDescriptors = [descriptor]
        isSyncing = false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FileNode, let tableColumn,
              let column = Column(rawValue: tableColumn.identifier.rawValue) else { return nil }
        if column == .name {
            let cell = makeView(withIdentifier: tableColumn.identifier, owner: nil) as? NameCell ?? NameCell()
            cell.identifier = tableColumn.identifier
            cell.show(node.entry, identifier: area.accessibilityIdentifier(of: node.entry))
            cell.alphaValue = area.isDimmed(node.entry) ? 0.5 : 1
            return cell
        }
        let cell = makeView(withIdentifier: tableColumn.identifier, owner: nil) as? DetailCell ?? DetailCell()
        cell.identifier = tableColumn.identifier
        cell.show(text(of: node.entry, in: column), alignment: column == .size ? .right : .left)
        return cell
    }

    private func text(of entry: FileEntry, in column: Column) -> String {
        switch column {
        case .name: entry.name
        case .modified: entry.modified.map(Format.date) ?? "--"
        case .size: entry.size.map(Format.size) ?? "--"
        case .kind: entry.kind
        }
    }
}

/// Icon and name.
private final class NameCell: NSTableCellView, FileCell {
    let nameField = NameField.make()
    let iconView = NSImageView()

    init() {
        super.init(frame: .zero)
        textField = nameField
        imageView = iconView
        iconView.hideFromAccessibility()
        for view in [iconView, nameField] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),
            nameField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            nameField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            nameField.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func show(_ entry: FileEntry, identifier: String) {
        nameField.show(entry.name)
        nameField.toolTip = entry.name
        setAccessibilityIdentifier(identifier)
        IconProvider.setIcon(of: entry, on: iconView, size: 16)
    }

    /// The area from which the entry can be dragged.
    var contentFrame: NSRect {
        let width = min(nameField.intrinsicContentSize.width, nameField.frame.width)
        return NSRect(x: 0, y: 0, width: nameField.frame.minX + width, height: bounds.height)
    }
}

/// Secondary text such as size and date.
private final class DetailCell: NSTableCellView {
    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        textField = label
        label.lineBreakMode = .byTruncatingTail
        label.textColor = .secondaryLabelColor
        label.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func show(_ text: String, alignment: NSTextAlignment) {
        label.stringValue = text
        label.alignment = alignment
    }
}

enum Format {
    static func size(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

    static func date(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
