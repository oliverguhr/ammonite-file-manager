import AmmoniteCore
import AppKit

/// Shows the path of the current folder as clickable segments and lets a person edit it as text.
final class PathBar: NSView, NSTextFieldDelegate {
    static let height: CGFloat = 32

    /// Called with the folder to show and the entries to select in it.
    var onNavigate: ((String, [FileEntry.ID]) -> Void)?
    /// Called when editing ends, so that the file view can take the keyboard focus back.
    var onEndEditing: (() -> Void)?
    var onOpenInTerminal: ((String) -> Void)?
    var path = "/" {
        didSet {
            endEditing()
            rebuild()
        }
    }

    private var segments: [SegmentButton] = []
    private var separators: [NSImageView] = []
    private let ellipsis = NSPopUpButton(frame: .zero, pullsDown: true)
    private let field = NSTextField()
    private let invalidLabel = NSTextField(labelWithString: L("No such folder"))
    private var completer = PathCompleter()

    var isEditing: Bool { !field.isHidden }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(L("Path"))
        setAccessibilityIdentifier("pathbar")

        ellipsis.isBordered = false
        (ellipsis.cell as? NSPopUpButtonCell)?.arrowPosition = .noArrow
        ellipsis.setAccessibilityLabel(L("Hidden path segments"))
        ellipsis.setAccessibilityIdentifier("pathbar.ellipsis")
        addSubview(ellipsis)

        field.isHidden = true
        field.delegate = self
        field.lineBreakMode = .byTruncatingHead
        field.cell?.isScrollable = true
        field.bezelStyle = .roundedBezel
        field.setAccessibilityLabel(L("Path"))
        field.setAccessibilityIdentifier("pathbar.field")
        addSubview(field)

        invalidLabel.isHidden = true
        invalidLabel.textColor = .systemRed
        invalidLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        invalidLabel.setAccessibilityIdentifier("pathbar.invalid")
        addSubview(invalidLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    // MARK: Segments

    private func rebuild() {
        (segments + separators as [NSView]).forEach { $0.removeFromSuperview() }
        let all = PathSegment.segments(of: path)
        segments = all.enumerated().map { index, segment in
            let button = SegmentButton(segment, isCurrent: index == all.count - 1)
            button.target = self
            button.action = #selector(openSegment)
            button.menu = menu(for: segment.path)
            return button
        }
        separators = all.dropFirst().map { _ in
            let image = NSImageView(image: NSImage(systemSymbolName: "chevron.compact.forward", accessibilityDescription: nil)!)
            image.contentTintColor = .tertiaryLabelColor
            image.setAccessibilityElement(false)
            return image
        }
        (segments + separators as [NSView]).forEach { addSubview($0) }
        setAccessibilityValue(path)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let spacing: CGFloat = 12
        let widths = segments.map { ceil($0.intrinsicContentSize.width) + spacing }
        let ellipsisWidth: CGFloat = 26 + spacing
        let area = bounds.insetBy(dx: 8, dy: 0)
        let hidden = PathSegment.hiddenRange(widths: widths, ellipsis: ellipsisWidth, available: area.width)

        var x = area.minX
        ellipsis.isHidden = hidden.isEmpty || isEditing
        for (index, segment) in segments.enumerated() {
            let isHidden = hidden.contains(index) || isEditing
            segment.isHidden = isHidden
            // The separator belongs to the segment after it.
            let separator = index > 0 ? separators[index - 1] : nil
            separator?.isHidden = isHidden && index != hidden.lowerBound || isEditing
            if index == hidden.lowerBound, !hidden.isEmpty {
                separator?.frame = NSRect(x: x - spacing, y: 0, width: spacing, height: bounds.height)
                ellipsis.frame = NSRect(x: x, y: (bounds.height - 22) / 2, width: ellipsisWidth - spacing, height: 22)
                x += ellipsisWidth
            }
            guard !hidden.contains(index) else { continue }
            separator?.frame = NSRect(x: x - spacing, y: 0, width: spacing, height: bounds.height)
            // Only the current folder can be wider than the remaining space.
            let width = min(widths[index] - spacing, area.maxX - x)
            segment.frame = NSRect(x: x, y: (bounds.height - 22) / 2, width: max(width, 0), height: 22)
            x += width + spacing
        }
        rebuildEllipsisMenu(hidden)

        let labelWidth = invalidLabel.isHidden ? 0 : ceil(invalidLabel.intrinsicContentSize.width) + 8
        field.frame = NSRect(x: area.minX, y: (bounds.height - 24) / 2, width: area.width - labelWidth, height: 24)
        invalidLabel.frame = NSRect(x: field.frame.maxX + 8, y: (bounds.height - 14) / 2, width: labelWidth, height: 14)
    }

    private func rebuildEllipsisMenu(_ hidden: Range<Int>) {
        let menu = NSMenu()
        // The first item is the title of a pull-down button.
        menu.addItem(withTitle: "…", action: nil, keyEquivalent: "")
        for segment in segments[hidden.clamped(to: segments.indices)].map(\.segment) {
            let item = menu.addItem(withTitle: segment.name, action: #selector(openMenuItem), keyEquivalent: "")
            item.target = self
            item.representedObject = segment.path
        }
        ellipsis.menu = menu
    }

    private func menu(for path: String) -> NSMenu {
        let menu = NSMenu()
        for (title, action) in [
            (L("Copy Path"), #selector(copyPath)), (L("Open in Terminal"), #selector(openInTerminal)),
        ] {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = path
        }
        return menu
    }

    @objc private func openSegment(_ sender: SegmentButton) {
        // The entry that leads back to where the person came from is selected, as when going up.
        let segments = PathSegment.segments(of: path)
        let child = segments.firstIndex(of: sender.segment).map { $0 + 1 }
        onNavigate?(sender.segment.path, child.flatMap { $0 < segments.count ? [segments[$0].path] : nil } ?? [])
    }

    @objc private func openMenuItem(_ sender: NSMenuItem) {
        onNavigate?(sender.representedObject as! String, [])
    }

    @objc private func copyPath(_ sender: NSMenuItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(sender.representedObject as! String, forType: .string)
    }

    @objc private func openInTerminal(_ sender: NSMenuItem) {
        onOpenInTerminal?(sender.representedObject as! String)
    }

    // MARK: Editing

    override func mouseDown(with event: NSEvent) { beginEditing() }

    func beginEditing() {
        field.stringValue = path
        field.isHidden = false
        setInvalid(false)
        needsLayout = true
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectAll(nil)
    }

    private func endEditing() {
        guard isEditing else { return }
        field.isHidden = true
        invalidLabel.isHidden = true
        needsLayout = true
        onEndEditing?()
    }

    private func setInvalid(_ isInvalid: Bool) {
        guard invalidLabel.isHidden == isInvalid else { return }
        invalidLabel.isHidden = !isInvalid
        field.textColor = isInvalid ? .systemRed : .textColor
        needsLayout = true
        guard isInvalid else { return }
        NSAccessibility.post(element: field, notification: .announcementRequested, userInfo: [
            .announcement: invalidLabel.stringValue, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    /// Looks the path up off the main thread, because it can be on a slow network volume.
    private func submit() {
        let (text, folder) = (field.stringValue, path)
        Task {
            let destination = await Task.detached { PathInput.destination(for: text, relativeTo: folder) }.value
            guard isEditing, field.stringValue == text else { return }
            guard let destination else { return setInvalid(true) }
            endEditing()
            onNavigate?(destination.folder, destination.selection.map { [$0] } ?? [])
        }
    }

    private func complete() {
        let (text, folder, current) = (field.stringValue, path, completer)
        Task {
            let (next, result) = await Task.detached {
                var completer = current
                let result = completer.complete(text, relativeTo: folder)
                return (completer, result)
            }.value
            guard isEditing, field.stringValue == text else { return }
            completer = next
            guard let result else { return NSSound.beep() }
            field.stringValue = result
            field.currentEditor()?.selectedRange = NSRange(location: (result as NSString).length, length: 0)
            setInvalid(false)
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(insertNewline): submit()
        case #selector(insertTab): complete()
        case #selector(cancelOperation): endEditing()
        default: return false
        }
        return true
    }

    func controlTextDidChange(_ notification: Notification) { setInvalid(false) }

    func controlTextDidEndEditing(_ notification: Notification) { endEditing() }
}

/// One clickable folder of the path.
private final class SegmentButton: NSButton {
    let segment: PathSegment

    init(_ segment: PathSegment, isCurrent: Bool) {
        self.segment = segment
        super.init(frame: .zero)
        // This bezel style ignores the tint color for its title.
        attributedTitle = NSAttributedString(string: segment.name, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: isCurrent ? .semibold : .regular),
            .foregroundColor: isCurrent ? NSColor.labelColor : .secondaryLabelColor,
        ])
        bezelStyle = .accessoryBarAction
        showsBorderOnlyWhileMouseInside = true
        lineBreakMode = .byTruncatingMiddle
        toolTip = segment.path
        setAccessibilityLabel(segment.name)
        setAccessibilityIdentifier("pathbar.segment." + segment.path)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }
}
