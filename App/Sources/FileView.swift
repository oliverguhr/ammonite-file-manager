import AmmoniteCore
import AppKit

/// What the list view and the icon view have in common. Both only translate between points and
/// entries and render the selection; `FileAreaController` handles their input.
protocol FileView: NSView {
    /// The entry that a click at this point hits.
    func entry(at point: NSPoint) -> FileEntry.ID?
    /// Whether a drag that starts here picks up the entry instead of drawing a selection rectangle.
    func isOnContent(_ point: NSPoint, of id: FileEntry.ID) -> Bool
    func entries(in rect: NSRect) -> [FileEntry.ID]
    /// The icon and the name of an entry, if it is on screen.
    func cell(for id: FileEntry.ID) -> FileCell?
    func reloadEntries()
    func renderSelection()
    func scrollToEntry(_ id: FileEntry.ID)
}

/// The visible representation of one entry.
protocol FileCell: NSView {
    var nameField: NameField { get }
    var iconView: NSImageView { get }
}

/// The name of an entry, which turns into a text field for renaming.
final class NameField: NSTextField, NSTextFieldDelegate {
    private var completion: ((String?) -> Void)?
    private var originalName = ""

    static func make() -> NameField {
        let field = NameField(labelWithString: "")
        field.lineBreakMode = .byTruncatingMiddle
        field.delegate = field
        return field
    }

    var isRenaming: Bool { completion != nil }

    /// Starts editing with the name selected up to its extension. The completion receives `nil` when
    /// the person cancels.
    func beginRenaming(selectExtension: Bool, completion: @escaping (String?) -> Void) {
        originalName = stringValue
        self.completion = completion
        isEditable = true
        isBezeled = true
        bezelStyle = .squareBezel
        drawsBackground = true
        backgroundColor = .textBackgroundColor
        textColor = .textColor
        setAccessibilityIdentifier("rename")
        window?.makeFirstResponder(self)
        let base = selectExtension ? originalName : (originalName as NSString).deletingPathExtension
        currentEditor()?.selectedRange = NSRange(location: 0, length: (base as NSString).length)
    }

    private func finish(_ name: String?) {
        guard let completion else { return }
        self.completion = nil
        isEditable = false
        isBezeled = false
        drawsBackground = false
        setAccessibilityIdentifier(nil)
        stringValue = originalName
        completion(name)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(cancelOperation(_:)) else { return false }
        finish(nil)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        finish(stringValue == originalName ? nil : stringValue)
    }
}
