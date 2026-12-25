import AmmoniteCore
import AppKit

extension NSDraggingInfo {
    var paths: [String] {
        let urls = draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        return (urls as? [URL] ?? []).map(\.path)
    }

    /// Files that the other app creates only when they are dropped, such as attachments of a mail.
    var promises: [NSFilePromiseReceiver] {
        draggingPasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
    }

    /// What a drop on this folder does. The system removes the operations from the mask that the
    /// pressed modifier keys exclude.
    func operation(onto folder: String) -> NSDragOperation {
        let mask = draggingSourceOperationMask
        let paths = paths
        if paths.isEmpty { return promises.isEmpty ? [] : .copy }
        return switch DropRules.action(
            for: paths, onto: folder, canCopy: mask.contains(.copy), canMove: !mask.isDisjoint(with: [.move, .generic])
        ) {
        case .copy: .copy
        case .move: mask.contains(.move) ? .move : .generic
        case nil: []
        }
    }
}

let droppableTypes = [.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

/// Handles files that are dragged over a file view. The list and the icon view behave the same.
final class DropController {
    /// Called when a drag rests on a folder.
    var onSpringOpen: ((String) -> Void)?
    var onDrop: ((NSDraggingInfo, _ folder: String, _ isMove: Bool) -> Void)?

    /// The folder below the mouse, or `nil` for the folder that the view shows.
    private(set) var target: FileEntry?
    private let highlight = DropHighlight()
    private var springTask: Task<Void, Never>?

    func update(_ info: NSDraggingInfo, in view: FileView, area: FileAreaController) -> NSDragOperation {
        let point = view.convert(info.draggingLocation, from: nil)
        scroll(view, near: point)
        let hovered = view.entry(at: point).flatMap { area.folder.node($0)?.entry }.flatMap { $0.isFolder ? $0 : nil }
        var folder = hovered
        var operation = info.operation(onto: hovered?.path ?? area.folder.path)
        if operation.isEmpty, hovered != nil {
            // For example when the folder itself is dragged; then the drop goes next to it.
            folder = nil
            operation = info.operation(onto: area.folder.path)
        }
        show(operation.isEmpty ? nil : folder, isAccepted: !operation.isEmpty, in: view)
        return operation
    }

    private func show(_ folder: FileEntry?, isAccepted: Bool, in view: FileView) {
        if folder?.id != target?.id {
            springTask?.cancel()
            target = folder
            if let folder { springTask = spring(open: folder.path) }
        }
        guard isAccepted else { return highlight.removeFromSuperview() }
        highlight.frame = folder.flatMap { view.frame(of: $0.id) }?.insetBy(dx: 1, dy: 1) ?? view.visibleRect.insetBy(dx: 2, dy: 2)
        if highlight.superview !== view { view.addSubview(highlight) }
    }

    private func spring(open path: String) -> Task<Void, Never> {
        // The delay that is set in System Settings.
        let delay = UserDefaults.standard.object(forKey: "com.apple.springing.delay") as? Double ?? 0.5
        let isEnabled = UserDefaults.standard.object(forKey: "com.apple.springing.enabled") as? Bool ?? true
        return Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, isEnabled else { return }
            end()
            onSpringOpen?(path)
        }
    }

    /// Scrolls while the mouse is close to the upper or lower edge.
    private func scroll(_ view: FileView, near point: NSPoint) {
        let visible = view.visibleRect
        let margin: CGFloat = 24
        guard visible.contains(point), visible.height > 4 * margin else { return }
        let offset: CGFloat = point.y < visible.minY + margin ? -12 : point.y > visible.maxY - margin ? 12 : 0
        if offset != 0 { view.scrollToVisible(visible.offsetBy(dx: 0, dy: offset)) }
    }

    func perform(_ info: NSDraggingInfo, in view: FileView, area: FileAreaController) -> Bool {
        let operation = update(info, in: view, area: area)
        let folder = target?.path ?? area.folder.path
        end()
        guard !operation.isEmpty else { return false }
        onDrop?(info, folder, operation != .copy)
        return true
    }

    func end() {
        springTask?.cancel()
        target = nil
        highlight.removeFromSuperview()
    }
}

/// Marks the folder that receives the dragged files.
private final class DropHighlight: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityIdentifier("drop-highlight")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var wantsUpdateLayer: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateLayer() {
        layer?.cornerRadius = 6
        layer?.borderWidth = 2
        layer?.borderColor = NSColor.controlAccentColor.cgColor
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.1).cgColor
    }
}

extension FileAreaController: NSDraggingSource {
    /// Starts dragging the selected entries out of a view.
    func beginDrag(with event: NSEvent, in view: FileView) {
        let start = view.convert(event.locationInWindow, from: nil)
        let session = view.beginDraggingSession(with: draggingItems(in: view, start: start), event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingItems(in view: FileView, start: NSPoint) -> [NSDraggingItem] {
        selectedEntries.map { entry in
            let item = NSDraggingItem(pasteboardWriter: entry.url as NSURL)
            // Entries outside of the visible area join the drag at the mouse.
            let icon = view.cell(for: entry.id)?.iconView
            let frame = icon.map { view.convert($0.bounds, from: $0) } ?? NSRect(x: start.x - 8, y: start.y - 8, width: 16, height: 16)
            item.setDraggingFrame(frame, contents: icon?.image)
            return item
        }
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .withinApplication ? [.copy, .move, .generic, .link] : [.copy, .move, .generic, .link, .delete]
    }

    func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        guard operation == .delete else { return }
        // Dropping on the Trash in the Dock leaves the work to the app that the files come from.
        let paths = selectedEntries.map(\.path).filter { FileManager.default.fileExists(atPath: $0) }
        if !paths.isEmpty { Task { await OperationCenter.shared.perform(.trash(paths), in: view.window) } }
    }
}
