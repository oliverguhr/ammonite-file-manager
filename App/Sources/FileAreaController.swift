import AmmoniteCore
import AppKit

/// Shows the contents of one folder and turns the input of both views into selection changes.
final class FileAreaController: NSViewController {
    /// Opens files and navigates into folders.
    var onOpen: (([FileEntry]) -> Void)?
    var onSort: ((SortKey, Bool) -> Void)?
    /// Called when the entries or the selection change.
    var onChange: (() -> Void)?

    private(set) var folder = FolderModel(path: "/", options: ListingOptions())
    private(set) var selection = SelectionModel()

    private(set) lazy var listView = ListView(area: self)
    var fileView: FileView { listView }

    private let scrollView = NSScrollView()
    private let message = MessageView()
    private var watcher: FolderWatcher?
    private var pendingSelection: [FileEntry.ID] = []

    override func loadView() {
        view = NSView()
        for child in [scrollView, message] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            message.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            message.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            message.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40),
        ])
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = fileView
        message.isHidden = true
    }

    // MARK: Contents

    func show(_ path: String, options: ListingOptions, selecting ids: [FileEntry.ID] = []) {
        folder.onChange = nil
        folder = FolderModel(path: path, options: options)
        folder.onChange = { [weak self] in self?.entriesChanged() }
        selection = SelectionModel()
        pendingSelection = ids
        listView.showSortOrder(options)
        message.isHidden = true
        fileView.reloadEntries()
        scrollView.contentView.scroll(to: .zero)
        onChange?()

        let folder = folder
        watcher = FolderWatcher(path: path) { changed in
            Task { await folder.refresh(changed: changed) }
        }
        Task { await folder.load() }
    }

    func setOptions(_ options: ListingOptions) {
        listView.showSortOrder(options)
        Task { [folder] in await folder.setOptions(options) }
    }

    func expand(_ node: FileNode) {
        Task { [folder] in await folder.expand(node) }
    }

    func collapse(_ node: FileNode) {
        Task { [folder] in await folder.collapse(node) }
    }

    /// Selects entries now or, when they are not listed yet, as soon as they appear.
    func select(_ ids: [FileEntry.ID]) {
        pendingSelection = ids
        applyPendingSelection()
    }

    var selectedEntries: [FileEntry] {
        selection.selectedInOrder.compactMap { folder.node($0)?.entry }
    }

    private func entriesChanged() {
        selection.setOrder(folder.visible.map(\.entry.id))
        fileView.reloadEntries()
        applyPendingSelection()
        message.show(error: folder.error, isEmpty: folder.visible.isEmpty, isFiltered: !folder.options.filter.isEmpty)
        // Text on striped rows is hard to read.
        listView.usesAlternatingRowBackgroundColors = message.isHidden
        onChange?()
    }

    private func applyPendingSelection() {
        guard !pendingSelection.isEmpty, pendingSelection.contains(where: { selection.position(of: $0) != nil }) else {
            return
        }
        selection.select(pendingSelection)
        pendingSelection = []
        selectionChanged()
    }

    /// The path below the shown folder is stable and unique, also in expanded folders.
    func accessibilityIdentifier(of entry: FileEntry) -> String {
        "entry." + entry.path.dropFirst(folder.path == "/" ? 1 : folder.path.count + 1)
    }

    func isDimmed(_ entry: FileEntry) -> Bool { entry.isHidden }

    // MARK: Selection

    func handle(_ input: SelectionModel.Input) {
        selection.handle(input)
        selectionChanged()
    }

    private func selectionChanged() {
        fileView.renderSelection()
        if let lead = selection.lead { fileView.scrollToEntry(lead) }
        onChange?()
    }

    func selectFromAccessibility(_ ids: [FileEntry.ID]) {
        selection.select(ids)
        onChange?()
    }

    @objc override func selectAll(_ sender: Any?) {
        selection.handle(.selectAll)
        fileView.renderSelection()
        onChange?()
    }

    // MARK: Mouse

    func mouseDown(with event: NSEvent, in view: FileView) {
        guard let window = view.window else { return }
        window.makeFirstResponder(view)
        let start = view.convert(event.locationInWindow, from: nil)
        let toggling = event.modifierFlags.contains(.command)
        let extending = event.modifierFlags.contains(.shift)
        let previous = selection

        guard let id = view.entry(at: start) else {
            if !toggling, !extending { handle(.clear) }
            trackRectangle(from: start, adding: toggling, to: previous, in: view)
            return
        }
        if event.clickCount == 2, !toggling, !extending {
            open()
            return
        }
        // A click on a selected entry takes effect on release, so that a drag moves all of them.
        let isDeferred = selection.selected.contains(id) && !extending
        if !isDeferred { select(clicked: id, toggling, extending) }

        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp {
                if isDeferred { select(clicked: id, toggling, extending) }
                return
            }
            let point = view.convert(next.locationInWindow, from: nil)
            guard hypot(point.x - start.x, point.y - start.y) > 4 else { continue }
            if !view.isOnContent(start, of: id) {
                trackRectangle(from: start, adding: toggling, to: previous, in: view)
            }
            return
        }
    }

    private func select(clicked id: FileEntry.ID, _ toggling: Bool, _ extending: Bool) {
        handle(.click(id, toggling: toggling, extending: extending))
    }

    /// Draws a selection rectangle until the mouse button is released.
    private func trackRectangle(from start: NSPoint, adding: Bool, to previous: SelectionModel, in view: FileView) {
        guard let window = view.window else { return }
        let rectangle = SelectionRectangle()
        NSEvent.startPeriodicEvents(afterDelay: 0.1, withPeriod: 0.05)
        defer {
            NSEvent.stopPeriodicEvents()
            rectangle.removeFromSuperview()
        }
        var lastDrag: NSEvent?
        while let event = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .periodic]) {
            if event.type == .leftMouseUp { return }
            if event.type == .leftMouseDragged { lastDrag = event }
            // Periodic events keep scrolling while the mouse rests outside of the view.
            guard let drag = lastDrag, view.autoscroll(with: drag) || event.type == .leftMouseDragged else { continue }
            let point = view.convert(drag.locationInWindow, from: nil)
            let frame = NSRect(
                x: min(start.x, point.x), y: min(start.y, point.y),
                width: abs(point.x - start.x), height: abs(point.y - start.y)
            )
            if rectangle.superview == nil { view.addSubview(rectangle) }
            rectangle.frame = frame
            selection = previous
            selection.handle(.rectangle(view.entries(in: frame), adding: adding))
            view.renderSelection()
            onChange?()
        }
    }

    // MARK: Keyboard

    /// Returns `false` when the key has no meaning in a file view.
    func keyDown(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control])
        guard modifiers.isEmpty, let key = event.specialKey ?? event.characters?.unicodeScalars.first.map({
            NSEvent.SpecialKey(rawValue: Int($0.value))
        }) else { return false }
        let extending = event.modifierFlags.contains(.shift)
        switch key {
        case .upArrow: handle(.arrow(.up, extending: extending))
        case .downArrow: handle(.arrow(.down, extending: extending))
        case .leftArrow, .rightArrow: expandOrCollapseSelection(expand: key == .rightArrow)
        case NSEvent.SpecialKey(rawValue: 0x1B): handle(.clear)
        default: return false
        }
        return true
    }

    /// In the list, the horizontal arrow keys expand and collapse folders as in Finder.
    private func expandOrCollapseSelection(expand: Bool) {
        let nodes = selection.selectedInOrder.compactMap(folder.node)
        let affected = nodes.filter { $0.entry.isFolder && $0.isExpanded != expand }
        if affected.isEmpty, !expand, nodes.count == 1 {
            let parent = (nodes[0].entry.path as NSString).deletingLastPathComponent
            if selection.position(of: parent) != nil { handle(.click(parent)) }
            return
        }
        for node in affected { listView.expandOrCollapse(node, expand: expand) }
    }

    func open() {
        let entries = selectedEntries
        if !entries.isEmpty { onOpen?(entries) }
    }
}

/// The translucent rectangle shown while dragging over empty space.
private final class SelectionRectangle: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityIdentifier("selection-rectangle")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
        layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.6).cgColor
        layer?.borderWidth = 1
    }
}
