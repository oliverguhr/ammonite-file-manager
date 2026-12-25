import AmmoniteCore
import AppKit

/// Shows the path of the current folder as clickable segments.
final class PathBar: NSView {
    static let height: CGFloat = 32

    var onNavigate: ((String) -> Void)?
    var path = "/" { didSet { rebuild() } }

    private let stack = NSStackView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(L("Path"))
        setAccessibilityIdentifier("pathbar")
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    private func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for segment in PathSegment.segments(of: path) {
            let button = NSButton(title: segment.name, target: self, action: #selector(openSegment))
            button.isBordered = false
            button.identifier = .init(segment.path)
            button.setAccessibilityIdentifier("pathbar.segment." + segment.path)
            stack.addArrangedSubview(button)
        }
    }

    @objc private func openSegment(_ sender: NSButton) {
        guard let path = sender.identifier?.rawValue else { return }
        onNavigate?(path)
    }
}
