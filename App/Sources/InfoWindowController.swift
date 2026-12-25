import AmmoniteCore
import AppKit

/// Shows the details of one item, or a summary of several.
final class InfoWindowController: NSWindowController, NSWindowDelegate {
    private static var open: [InfoWindowController] = []

    private let paths: [String]
    private let grid = NSGridView()
    private let sizeField = InfoWindowController.valueField(L("Calculating…"), identifier: "info.size")
    private var task: Task<Void, Never>?

    /// Brings an open window for the same items to the front instead of opening another one.
    @discardableResult
    static func show(_ paths: [String]) -> InfoWindowController? {
        guard !paths.isEmpty else { return nil }
        let controller = open.first { $0.paths == paths } ?? InfoWindowController(paths)
        if !open.contains(controller) { open.append(controller) }
        controller.showWindow(nil)
        return controller
    }

    private init(_ paths: [String]) {
        self.paths = paths
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 300), styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered, defer: true
        )
        super.init(window: window)
        window.title = paths.count == 1 ? L("Info: %@", paths[0].lastComponent) : L("Info: %lld items", paths.count)
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.delegate = self
        window.contentView = makeContent()
        load()
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
        if let last = Self.open.last?.window { window.setFrameTopLeftPoint(last.cascadeTopLeft(from: .zero)) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func windowWillClose(_ notification: Notification) {
        task?.cancel()
        Self.open.removeAll { $0 === self }
    }

    private func makeContent() -> NSView {
        let icon = NSImageView()
        icon.image = paths.count == 1 ? NSWorkspace.shared.icon(forFile: paths[0])
            : NSImage(named: NSImage.multipleDocumentsName)
        icon.setAccessibilityElement(false)
        let name = NSTextField(wrappingLabelWithString: paths.count == 1 ? paths[0].lastComponent : L("%lld items", paths.count))
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        name.maximumNumberOfLines = 3
        name.lineBreakMode = .byTruncatingMiddle
        name.setAccessibilityIdentifier("info.name")
        let header = NSStackView(views: [icon, name])
        header.spacing = 12

        grid.rowSpacing = 6
        grid.columnSpacing = 8
        let stack = NSStackView(views: [header, grid])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 20, right: 20)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 48), icon.heightAnchor.constraint(equalToConstant: 48),
            stack.widthAnchor.constraint(equalToConstant: 400),
        ])
        return stack
    }

    /// Reading the details of one item is quick; the size of a folder can take minutes.
    private func load() {
        if paths.count == 1, let info = ItemInfo(path: paths[0]) {
            add(L("Kind"), info.kind, "kind")
            add(L("Size"), sizeField)
            add(L("Where"), paths[0], "path")
            if let destination = info.linkDestination { add(L("Leads to"), destination, "link") }
            for (label, date, identifier) in [
                (L("Created"), info.created, "created"), (L("Modified"), info.modified, "modified"),
                (L("Last opened"), info.opened, "opened"),
            ] {
                if let date { add(label, Format.date(date), identifier) }
            }
            add(L("Owner"), "\(info.owner) (\(info.group))", "owner")
            add(L("Permissions"), info.permissions, "permissions")
            if info.isLocked { add(L("Locked"), L("Yes"), "locked") }
        } else {
            add(L("Size"), sizeField)
            add(L("Where"), (paths[0] as NSString).deletingLastPathComponent, "path")
        }
        grid.column(at: 0).xPlacement = .trailing
        task = Task { [paths, weak self] in
            guard let size = await ItemInfo.size(of: paths) else { return }
            let short = Format.size(size.bytes)
            let exact = size.bytes < 1000 ? short : L("%@ (%@ bytes)", short, size.bytes.formatted())
            self?.sizeField.stringValue = size.items > 0 ? exact + "\n" + L("for %lld items", size.items) : exact
            if let window = self?.window, let content = window.contentView { window.setContentSize(content.fittingSize) }
        }
    }

    private func add(_ label: String, _ value: String, _ identifier: String) {
        add(label, Self.valueField(value, identifier: "info." + identifier))
    }

    private func add(_ label: String, _ field: NSTextField) {
        let title = NSTextField(labelWithString: label + ":")
        title.textColor = .secondaryLabelColor
        field.setAccessibilityLabel(label)
        grid.addRow(with: [title, field]).rowAlignment = .firstBaseline
    }

    /// The values can be selected and copied.
    private static func valueField(_ text: String, identifier: String) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.isSelectable = true
        field.lineBreakMode = .byCharWrapping
        field.preferredMaxLayoutWidth = 260
        field.setAccessibilityIdentifier(identifier)
        return field
    }
}
