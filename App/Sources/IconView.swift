import AmmoniteCore
import AppKit

/// The icon view: a grid of thumbnails in reading order.
final class IconView: NSCollectionView, FileView {
    unowned let area: FileAreaController
    private let grid = GridLayout()
    private var entries: [FileNode] = []
    private var isSyncing = false
    /// Not the view itself: it forwards some calls to its delegate and would call itself forever.
    private let selectionObserver = SelectionObserver()

    init(area: FileAreaController) {
        self.area = area
        super.init(frame: .zero)
        collectionViewLayout = grid
        isSelectable = true
        allowsMultipleSelection = true
        backgroundColors = [.textBackgroundColor]
        register(IconItem.self, forItemWithIdentifier: IconItem.identifier)
        dataSource = self
        delegate = selectionObserver
        selectionObserver.onChange = { [weak self] in self?.selectionChangedByAccessibility() }
        setAccessibilityLabel(L("Files"))
        setAccessibilityIdentifier("icons")
        registerForDraggedTypes(droppableTypes)
        grid.onColumnsChange = { [weak self] in self?.area.columnsChanged() }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updateEmphasis), name: name, object: nil)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    var columns: Int { grid.columns }

    var iconSize: CGFloat {
        get { grid.iconSize }
        set {
            guard newValue != grid.iconSize else { return }
            grid.iconSize = newValue
            reloadEntries()
        }
    }

    // MARK: Input

    override func mouseDown(with event: NSEvent) { area.mouseDown(with: event, in: self) }

    override func menu(for event: NSEvent) -> NSMenu? { area.contextMenu(for: event, in: self) }

    override func keyDown(with event: NSEvent) {
        if !area.keyDown(with: event) { super.keyDown(with: event) }
    }

    override func becomeFirstResponder() -> Bool {
        defer { updateEmphasis() }
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        defer { DispatchQueue.main.async { self.updateEmphasis() } }
        return super.resignFirstResponder()
    }

    /// The selection is drawn in the accent color only while the view has the keyboard focus.
    var isEmphasized: Bool { window?.isKeyWindow == true && window?.firstResponder === self }

    @objc private func updateEmphasis() {
        for case let item as IconItem in visibleItems() { item.updateSelection() }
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

    func entry(at point: NSPoint) -> FileEntry.ID? {
        grid.index(at: point).flatMap { entries.indices.contains($0) ? entries[$0].entry.id : nil }
    }

    func isOnContent(_ point: NSPoint, of id: FileEntry.ID) -> Bool { true }

    func entries(in rect: NSRect) -> [FileEntry.ID] {
        grid.indexes(touching: rect).filter(entries.indices.contains).map { entries[$0].entry.id }
    }

    func cell(for id: FileEntry.ID) -> FileCell? {
        guard let position = area.selection.position(of: id) else { return nil }
        return item(at: IndexPath(item: position, section: 0))?.view as? IconCell
    }

    func reloadEntries() {
        entries = area.folder.roots
        reloadData()
        renderSelection()
    }

    func renderSelection() {
        isSyncing = true
        let paths = area.selection.selected.compactMap(area.selection.position).map { IndexPath(item: $0, section: 0) }
        selectionIndexPaths = Set(paths)
        isSyncing = false
    }

    func frame(of id: FileEntry.ID) -> NSRect? { area.selection.position(of: id).map(grid.frame) }

    func scrollToEntry(_ id: FileEntry.ID) {
        if let frame = frame(of: id) { scrollToVisible(frame.insetBy(dx: 0, dy: -4)) }
    }
}

extension IconView: NSCollectionViewDataSource {
    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        entries.count
    }

    func collectionView(
        _ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let item = makeItem(withIdentifier: IconItem.identifier, for: indexPath) as! IconItem
        let entry = entries[indexPath.item].entry
        item.show(entry, size: iconSize, identifier: area.accessibilityIdentifier(of: entry), isDimmed: area.isDimmed(entry))
        return item
    }

    private func selectionChangedByAccessibility() {
        guard !isSyncing else { return }
        area.selectFromAccessibility(selectionIndexPaths.map { entries[$0.item].entry.id })
    }
}

/// Assistive technologies can change the selection directly.
private final class SelectionObserver: NSObject, NSCollectionViewDelegate {
    var onChange: (() -> Void)?

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) { onChange?() }

    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) { onChange?() }
}

/// A grid of equally sized cells. Every position is computed, so that the number of entries does not
/// matter.
private final class GridLayout: NSCollectionViewLayout {
    var iconSize: CGFloat = 64 { didSet { invalidateLayout() } }
    var onColumnsChange: (() -> Void)?
    private(set) var columns = 1
    private var count = 0
    private var columnWidth: CGFloat = 1
    private var width: CGFloat = 0
    private let margin: CGFloat = 12

    static let labelHeight: CGFloat = 34

    private var cellSize: NSSize {
        NSSize(width: max(iconSize + 28, 104), height: iconSize + 16 + Self.labelHeight + 8)
    }

    override func prepare() {
        guard let view = collectionView else { return }
        count = view.numberOfSections == 0 ? 0 : view.numberOfItems(inSection: 0)
        width = view.enclosingScrollView?.contentView.bounds.width ?? view.bounds.width
        let available = width - 2 * margin
        let newColumns = max(1, Int(available / cellSize.width))
        columnWidth = max(available / CGFloat(newColumns), cellSize.width)
        if newColumns != columns {
            columns = newColumns
            onColumnsChange?()
        }
    }

    override var collectionViewContentSize: NSSize {
        let rows = (count + columns - 1) / columns
        return NSSize(width: width, height: CGFloat(rows) * cellSize.height + 2 * margin)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        newBounds.width != width
    }

    func frame(of index: Int) -> NSRect {
        let (row, column) = (index / columns, index % columns)
        let x = margin + CGFloat(column) * columnWidth + (columnWidth - cellSize.width) / 2
        return NSRect(origin: NSPoint(x: x, y: margin + CGFloat(row) * cellSize.height), size: cellSize)
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        let attributes = NSCollectionViewLayoutAttributes(forItemWith: indexPath)
        attributes.frame = frame(of: indexPath.item)
        return attributes
    }

    override func layoutAttributesForElements(in rect: NSRect) -> [NSCollectionViewLayoutAttributes] {
        candidates(in: rect).compactMap { layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) }
    }

    /// All indexes in the rows that a rectangle covers.
    private func candidates(in rect: NSRect) -> Range<Int> {
        let first = max(0, Int((rect.minY - margin) / cellSize.height)) * columns
        let last = max(0, Int((rect.maxY - margin) / cellSize.height) + 1) * columns
        return min(first, count)..<max(min(first, count), min(last, count))
    }

    /// The parts of a cell that react to the mouse: the icon and the name below it.
    private func content(of index: Int) -> [NSRect] {
        let cell = frame(of: index)
        return [
            NSRect(x: cell.midX - iconSize / 2 - 4, y: cell.minY + 4, width: iconSize + 8, height: iconSize + 8),
            NSRect(x: cell.minX + 4, y: cell.minY + iconSize + 16, width: cell.width - 8, height: Self.labelHeight),
        ]
    }

    func index(at point: NSPoint) -> Int? {
        candidates(in: NSRect(origin: point, size: .zero)).first { index in
            content(of: index).contains { $0.contains(point) }
        }
    }

    func indexes(touching rect: NSRect) -> [Int] {
        // An empty rectangle at the start of a drag touches nothing.
        let rect = NSRect(origin: rect.origin, size: NSSize(width: max(rect.width, 1), height: max(rect.height, 1)))
        return candidates(in: rect).filter { index in content(of: index).contains { $0.intersects(rect) } }
    }
}

private final class IconItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("icon")
    private var cell: IconCell { view as! IconCell }

    override func loadView() { view = IconCell() }

    override var isSelected: Bool { didSet { updateSelection() } }

    func updateSelection() {
        cell.showSelection(isSelected, isEmphasized: (collectionView as? IconView)?.isEmphasized ?? false)
    }

    func show(_ entry: FileEntry, size: CGFloat, identifier: String, isDimmed: Bool) {
        cell.show(entry, size: size, identifier: identifier)
        cell.alphaValue = isDimmed ? 0.5 : 1
        updateSelection()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cell.cancelThumbnail()
    }
}

/// Icon or thumbnail with the name below it.
private final class IconCell: NSView, FileCell {
    let nameField = NameField.make()
    let iconView = NSImageView()
    private let iconBackground = NSBox()
    private let nameBackground = NSBox()
    private var iconSize: CGFloat = 64
    private var thumbnailTask: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        for box in [iconBackground, nameBackground] {
            box.boxType = .custom
            box.borderWidth = 0
            box.cornerRadius = 6
            box.isHidden = true
            box.setAccessibilityElement(false)
        }
        nameField.alignment = .center
        nameField.maximumNumberOfLines = 2
        nameField.cell?.wraps = true
        nameField.cell?.truncatesLastVisibleLine = true
        nameField.lineBreakMode = .byWordWrapping
        nameField.font = .systemFont(ofSize: 12)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.hideFromAccessibility()
        for view in [iconBackground, nameBackground, iconView, nameField] { addSubview(view) }
        setAccessibilityElement(true)
        setAccessibilityRole(.cell)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }

    /// Clicks go to the cell instead of its parts, because an image ignores the click that activates a window.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return nameField.isRenaming && hit.isDescendant(of: nameField) ? hit : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func show(_ entry: FileEntry, size: CGFloat, identifier: String) {
        iconSize = size
        nameField.show(entry.name)
        toolTip = entry.name
        setAccessibilityLabel(entry.name)
        setAccessibilityIdentifier(identifier)
        IconProvider.setIcon(of: entry, on: iconView, size: size)
        thumbnailTask = ThumbnailProvider.load(entry, size: size, into: iconView)
        needsLayout = true
    }

    func cancelThumbnail() { thumbnailTask?.cancel() }

    func showSelection(_ isSelected: Bool, isEmphasized: Bool) {
        iconBackground.isHidden = !isSelected
        nameBackground.isHidden = !isSelected
        iconBackground.fillColor = .unemphasizedSelectedContentBackgroundColor
        nameBackground.fillColor = isEmphasized ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor
        if !nameField.isRenaming {
            nameField.textColor = isSelected && isEmphasized ? .alternateSelectedControlTextColor : .labelColor
        }
        setAccessibilitySelected(isSelected)
    }

    override func layout() {
        super.layout()
        iconView.frame = NSRect(x: (bounds.width - iconSize) / 2, y: 8, width: iconSize, height: iconSize)
        iconBackground.frame = iconView.frame.insetBy(dx: -4, dy: -4)
        let available = NSSize(width: bounds.width - 8, height: GridLayout.labelHeight)
        let fitting = nameField.cell?.cellSize(forBounds: NSRect(origin: .zero, size: available)) ?? available
        let width = nameField.isRenaming ? available.width : min(ceil(fitting.width) + 4, available.width)
        nameField.frame = NSRect(
            x: (bounds.width - width) / 2, y: iconSize + 16, width: width, height: min(ceil(fitting.height), available.height)
        )
        nameBackground.frame = nameField.frame.insetBy(dx: -2, dy: 0)
    }
}
