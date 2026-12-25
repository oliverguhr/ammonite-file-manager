import AmmoniteCore
import AppKit

/// Lists the running file operations. It appears only when one of them takes a moment.
final class ProgressPanel {
    private var rows: [(control: OperationControl, row: ProgressRow)] = []
    private let stack = NSStackView()
    private var timer: Timer?
    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 80), styleMask: [.titled], backing: .buffered, defer: true
        )
        panel.title = L("File Operations")
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        stack.orientation = .vertical
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        panel.contentView = stack
        panel.center()
        return panel
    }()

    var isEmpty: Bool { rows.isEmpty }

    func add(_ control: OperationControl, title: String) {
        let row = ProgressRow(title: title) { control.cancel() }
        rows.append((control, row))
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            if rows.contains(where: { $0.control === control }) { showNow() }
        }
    }

    @discardableResult
    func showNow() -> NSPanel {
        for (_, row) in rows where row.superview == nil {
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
        }
        update()
        resize()
        // Working in the other windows continues.
        if !panel.isVisible { panel.orderFront(nil) }
        if timer == nil {
            let timer = Timer(timeInterval: 0.1, repeats: true) { _ in MainActor.assumeIsolated { self.update() } }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        return panel
    }

    func remove(_ control: OperationControl) {
        guard let index = rows.firstIndex(where: { $0.control === control }) else { return }
        rows.remove(at: index).row.removeFromSuperview()
        if rows.isEmpty {
            timer?.invalidate()
            timer = nil
            if panel.isVisible { panel.orderOut(nil) }
        } else if panel.isVisible {
            resize()
        }
    }

    func cancelAll() {
        for (control, _) in rows { control.cancel() }
    }

    private func update() {
        for (control, row) in rows { row.show(control.progress, isCancelled: control.isCancelled) }
    }

    private func resize() {
        stack.layoutSubtreeIfNeeded()
        let size = NSSize(width: 420, height: stack.fittingSize.height)
        panel.setContentSize(size)
    }
}

/// Title, progress bar, amount and remaining time of one operation.
private final class ProgressRow: NSView {
    private let bar = NSProgressIndicator()
    private let detail = NSTextField(labelWithString: "")
    private let onCancel: () -> Void

    init(title: String, onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setAccessibilityIdentifier("progress.title")
        detail.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingTail
        detail.setAccessibilityIdentifier("progress.detail")
        bar.isIndeterminate = true
        bar.maxValue = 1
        bar.setAccessibilityLabel(title)
        bar.setAccessibilityIdentifier("progress.bar")
        let cancel = NSButton(
            image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L("Cancel"))!,
            target: self, action: #selector(cancel)
        )
        cancel.isBordered = false
        cancel.contentTintColor = .secondaryLabelColor
        cancel.toolTip = L("Cancel")
        cancel.setAccessibilityIdentifier("progress.cancel")
        for view in [label, bar, detail, cancel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 4),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: cancel.leadingAnchor, constant: -8),
            cancel.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            cancel.trailingAnchor.constraint(equalTo: trailingAnchor),
            detail.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 2),
            detail.leadingAnchor.constraint(equalTo: leadingAnchor),
            detail.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            detail.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    @objc private func cancel() { onCancel() }

    func show(_ progress: OperationProgress, isCancelled: Bool) {
        let isIndeterminate = progress.fraction == nil
        if bar.isIndeterminate != isIndeterminate { bar.isIndeterminate = isIndeterminate }
        if isIndeterminate { bar.startAnimation(nil) }
        bar.doubleValue = progress.fraction ?? 0
        detail.stringValue = text(for: progress, isCancelled: isCancelled)
    }

    private func text(for progress: OperationProgress, isCancelled: Bool) -> String {
        if isCancelled { return L("Cancelling…") }
        if progress.isWaiting { return L("Waiting for other operations…") }
        guard progress.totalItems > 0 else { return progress.currentName.isEmpty ? L("Preparing…") : progress.currentName }
        // The number of items says more than the size when the files are tiny.
        let isTiny = progress.totalBytes < 1000 * Int64(progress.totalItems)
        let amount = isTiny ? L("%lld of %lld items", progress.completedItems, progress.totalItems)
            : L("%@ of %@", Format.size(progress.completedBytes), Format.size(progress.totalBytes))
        guard let remaining = progress.remaining else { return amount }
        let time = Duration.seconds(max(1, remaining.components.seconds))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 1))
        return amount + " — " + L("about %@ remaining", time)
    }
}
