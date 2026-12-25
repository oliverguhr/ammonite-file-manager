import AmmoniteCore
import AppKit

/// Number of items, selection and free space, below the file view.
final class StatusBar: NSView {
    static let height: CGFloat = 26

    let label = NSTextField(labelWithString: "")
    /// Adjusts the icon size; only shown in the icon view.
    let slider = NSSlider(value: 64, minValue: ViewSettings.iconSizes.lowerBound, maxValue: ViewSettings.iconSizes.upperBound, target: nil, action: nil)
    private let spinner = NSProgressIndicator()

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityIdentifier("status")
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.setAccessibilityLabel(L("Loading"))
        slider.controlSize = .small
        slider.isHidden = true
        slider.setAccessibilityLabel(L("Icon Size"))
        slider.setAccessibilityIdentifier("icon-size")
        let separator = NSBox()
        separator.boxType = .separator
        for view in [separator, label, spinner, slider] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            label.trailingAnchor.constraint(lessThanOrEqualTo: slider.leadingAnchor, constant: -8),
            slider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            slider.centerYAnchor.constraint(equalTo: centerYAnchor),
            slider.widthAnchor.constraint(equalToConstant: 100),
            spinner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    var isLoading = false {
        didSet {
            guard isLoading != oldValue else { return }
            if isLoading { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        }
    }
}
