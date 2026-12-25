import AmmoniteCore
import AppKit

/// Explains why no entries are shown: the folder is empty, filtered or cannot be read.
final class MessageView: NSStackView {
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private lazy var button = NSButton(
        title: L("Open Privacy Settings…"), target: self, action: #selector(openPrivacySettings)
    )

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        spacing = 8
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = .secondaryLabelColor
        title.setAccessibilityIdentifier("message")
        detail.textColor = .secondaryLabelColor
        detail.alignment = .center
        detail.preferredMaxLayoutWidth = 420
        detail.isSelectable = false
        button.setAccessibilityIdentifier("message.privacy-settings")
        for view in [title, detail, button] { addArrangedSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func show(error: DirectoryError?, isEmpty: Bool, isFiltered: Bool) {
        isHidden = error == nil && !isEmpty
        var explanation = ""
        switch error {
        case nil:
            title.stringValue = isFiltered ? L("No Matches") : L("Empty Folder")
        case .notFound:
            title.stringValue = L("This folder does not exist")
            explanation = L("It may have been moved, renamed or deleted, or its volume was ejected.")
        case .notAFolder:
            title.stringValue = L("This is not a folder")
        case .protected:
            title.stringValue = L("macOS protects this folder")
            explanation = L("To show its contents, allow Ammonite in System Settings under Privacy & Security > Full Disk Access, then open the folder again.")
        case .noPermission:
            title.stringValue = L("You do not have permission to open this folder")
            explanation = L("Its owner has not given you access to its contents.")
        case .other(let reason):
            title.stringValue = L("The folder cannot be shown")
            explanation = reason
        }
        detail.stringValue = explanation
        detail.isHidden = explanation.isEmpty
        button.isHidden = error != .protected
    }

    @objc private func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }
}
