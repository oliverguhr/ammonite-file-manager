import AppKit

extension NSControl {
    /// Sets what VoiceOver and the UI tests see. macOS presents the cell of a control instead of the
    /// control, and the cell does not inherit these values.
    func describe(_ identifier: String?, label: String? = nil) {
        for element in [self, cell] as [(any NSAccessibilityProtocol)?] {
            element?.setAccessibilityIdentifier(identifier)
            element?.setAccessibilityLabel(label)
        }
    }
}

extension NSImageView {
    /// For images that only repeat or decorate the text next to them.
    func hideFromAccessibility() {
        setAccessibilityElement(false)
        cell?.setAccessibilityElement(false)
    }
}
