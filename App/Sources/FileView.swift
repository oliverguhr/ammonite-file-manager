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
    func frame(of id: FileEntry.ID) -> NSRect?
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
    /// Receives the new name, or `nil` when it stays the same.
    typealias Completion = (_ name: String?, _ endedByKeyboard: Bool) -> Void

    private var completion: Completion?
    private var originalName = ""

    static func make() -> NameField {
        let field = NameField(labelWithString: "")
        field.lineBreakMode = .byTruncatingMiddle
        field.delegate = field
        return field
    }

    var isRenaming: Bool { completion != nil }

    /// Shows a name, also when the field is reused for a different entry while it is edited.
    func show(_ name: String) {
        cancelRenaming()
        stringValue = name
    }

    /// Starts editing with the name selected up to its extension.
    func beginRenaming(selectExtension: Bool, completion: @escaping Completion) {
        originalName = stringValue
        self.completion = completion
        isEditable = true
        drawsBackground = true
        backgroundColor = .textBackgroundColor
        textColor = .textColor
        focusRingType = .exterior
        setAccessibilityIdentifier("rename")
        setAccessibilityLabel(L("Name"))
        superview?.needsLayout = true
        window?.makeFirstResponder(self)
        let base = selectExtension ? originalName : (originalName as NSString).deletingPathExtension
        currentEditor()?.selectedRange = NSRange(location: 0, length: (base as NSString).length)
    }

    func cancelRenaming() { finish(nil, byKeyboard: false) }

    private func finish(_ name: String?, byKeyboard: Bool) {
        guard let completion else { return }
        self.completion = nil
        abortEditing()
        isEditable = false
        drawsBackground = false
        textColor = .labelColor
        setAccessibilityIdentifier(nil)
        stringValue = originalName
        superview?.needsLayout = true
        completion(name == originalName ? nil : name, byKeyboard)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(cancelOperation(_:)): finish(nil, byKeyboard: true)
        case #selector(insertNewline(_:)): finish(textView.string, byKeyboard: true)
        default: return false
        }
        return true
    }

    /// Clicking elsewhere accepts the name, as in Finder.
    func controlTextDidEndEditing(_ notification: Notification) {
        finish(stringValue, byKeyboard: false)
    }
}
