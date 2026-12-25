import AmmoniteCore
import AppKit
import Synchronization

/// Runs the file operations of all windows: shows their progress, asks about conflicts, reports errors
/// and makes them undoable.
final class OperationCenter {
    static let shared = OperationCenter()

    /// One history for all windows, because an operation often involves two of them.
    let undoManager = UndoManager()
    private let queue = FileOperationQueue()
    private let progress = ProgressPanel()
    /// Dialogs that an operation waits for.
    private var questions: Set<NSWindow> = []

    private init() { undoManager.groupsByEvent = false }

    var isBusy: Bool { !progress.isEmpty }

    /// Cancels everything and returns when nothing is left behind.
    func cancelAll() async {
        progress.cancelAll()
        for question in questions { question.sheetParent?.endSheet(question, returnCode: .abort) }
        while isBusy { try? await Task.sleep(for: .milliseconds(50)) }
    }

    @discardableResult
    func perform(_ operation: FileOperation, in window: NSWindow?) async -> OperationResult {
        let result = await run(operation, in: window)
        if !result.changes.isEmpty { registerUndo(UndoStep(result.changes), named: operation.undoName, in: window) }
        return result
    }

    private func run(_ operation: FileOperation, in window: NSWindow?) async -> OperationResult {
        let control = OperationControl()
        progress.add(control, title: operation.title)
        let result = await queue.run(operation, control: control) { conflict in
            // This closure runs on a background thread, which waits for the answer.
            let answer = Mutex(ConflictDecision(.cancel))
            let answered = DispatchSemaphore(value: 0)
            Task { @MainActor in
                let decision = await self.ask(about: conflict, in: window)
                answer.withLock { $0 = decision }
                answered.signal()
            }
            answered.wait()
            return answer.withLock { $0 }
        }
        progress.remove(control)
        if !result.failures.isEmpty { report(result.failures, of: operation, in: window) }
        return result
    }

    /// The window that asked for the operation may be closed in the meantime.
    private func dialogParent(_ window: NSWindow?) -> NSWindow {
        if let window, window.isVisible { return window }
        return NSApp.orderedWindows.first { $0.isVisible && $0.windowController is BrowserWindowController }
            ?? progress.showNow()
    }

    // MARK: Undo

    /// The changes to revert. They are known only after the previous step has finished.
    private final class UndoStep {
        var changes: [Change]
        var running: Task<Void, Never>?
        init(_ changes: [Change]) { self.changes = changes }
    }

    private func registerUndo(_ step: UndoStep, named name: String, in window: NSWindow?) {
        // During undo and redo the undo manager groups the counterpart itself.
        let isNew = !undoManager.isUndoing && !undoManager.isRedoing
        if isNew { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { [weak window] center in
            center.registerUndo(step, named: name, in: window)
            let previous = step.running
            step.running = Task {
                await previous?.value
                step.changes = await center.run(.revert(step.changes), in: window).changes
            }
        }
        undoManager.setActionName(name)
        if isNew { undoManager.endUndoGrouping() }
    }

    // MARK: Dialogs

    private func ask(about conflict: Conflict, in window: NSWindow?) async -> ConflictDecision {
        let (existing, new) = await Task.detached {
            (DirectoryReader.entry(conflict.destination), DirectoryReader.entry(conflict.source))
        }.value
        let alert = NSAlert()
        let folder = (conflict.destination as NSString).deletingLastPathComponent
        alert.messageText = L("“%@” already exists in “%@”", conflict.destination.lastComponent, folder.lastComponent)
        alert.informativeText = [
            existing.map { L("Existing item: %@", $0.summary) }, new.map { L("New item: %@", $0.summary) },
            L("If you replace the existing item, it is moved to the Trash."),
        ].compactMap(\.self).joined(separator: "\n")
        let choices: [(String, ConflictDecision.Choice, String)] = [
            (L("Keep Both"), .keepBoth, "keep-both"), (L("Replace"), .replace, "replace"), (L("Skip"), .skip, "skip"),
            (L("Cancel"), .cancel, "cancel"),
        ]
        for (title, choice, identifier) in choices {
            let button = alert.addButton(withTitle: title)
            button.setAccessibilityIdentifier("conflict." + identifier)
            button.hasDestructiveAction = choice == .replace
            if choice == .cancel { button.keyEquivalent = "\u{1B}" }
        }
        alert.showsSuppressionButton = conflict.hasMore
        alert.suppressionButton?.title = L("Apply to all further conflicts")
        alert.suppressionButton?.setAccessibilityIdentifier("conflict.apply-to-all")

        questions.insert(alert.window)
        defer { questions.remove(alert.window) }
        let response = await withCheckedContinuation { continuation in
            alert.beginSheetModal(for: dialogParent(window)) { continuation.resume(returning: $0) }
            // An alert with a destructive button takes Return away from its default button, which is a
            // harmless one here.
            alert.buttons[0].keyEquivalent = "\r"
        }
        let index = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        guard choices.indices.contains(index) else { return ConflictDecision(.cancel) }
        return ConflictDecision(choices[index].1, appliesToAll: alert.suppressionButton?.state == .on)
    }

    private func report(_ failures: [OperationFailure], of operation: FileOperation, in window: NSWindow?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        if failures.count == 1 {
            alert.messageText = L("“%@” could not be processed", failures[0].path.lastComponent)
            alert.informativeText = failures[0].error.explanation
        } else {
            alert.messageText = L("%lld items could not be processed", failures.count)
            let shown = failures.prefix(8).map { "“\($0.path.lastComponent)”: \($0.error.explanation)" }
            let rest = failures.count - shown.count
            alert.informativeText = (shown + (rest > 0 ? [L("… and %lld more", rest)] : [])).joined(separator: "\n")
        }
        alert.addButton(withTitle: L("OK")).setAccessibilityIdentifier("error.ok")
        alert.beginSheetModal(for: dialogParent(window))
    }
}

extension String {
    var lastComponent: String { (self as NSString).lastPathComponent }
}

private extension FileEntry {
    var summary: String {
        [size.map(Format.size), modified.map { L("modified %@", Format.date($0)) }].compactMap(\.self)
            .joined(separator: ", ")
    }
}

private extension FileOperation {
    var title: String {
        func subject(_ paths: [String]) -> String {
            paths.count == 1 ? "“\(paths[0].lastComponent)”" : L("%lld items", paths.count)
        }
        return switch self {
        case .copy(let paths, let folder): L("Copying %@ to “%@”", subject(paths), folder.lastComponent)
        case .move(let paths, let folder): L("Moving %@ to “%@”", subject(paths), folder.lastComponent)
        case .duplicate(let paths, _): L("Duplicating %@", subject(paths))
        case .compress(let paths, _): L("Compressing %@", subject(paths))
        case .trash(let paths): L("Moving %@ to the Trash", subject(paths))
        case .rename(let path, _): L("Renaming %@", subject([path]))
        case .newFolder: L("Creating a folder")
        case .makeAlias(let paths, _): L("Creating an alias of %@", subject(paths))
        case .revert: L("Undoing")
        }
    }

    /// The name that the Undo command shows.
    var undoName: String {
        switch self {
        case .copy: L("Copy")
        case .move: L("Move")
        case .duplicate: L("Duplicate")
        case .compress: L("Compress")
        case .trash: L("Move to Trash")
        case .rename: L("Rename")
        case .newFolder: L("New Folder")
        case .makeAlias: L("Make Alias")
        case .revert: ""
        }
    }
}

@MainActor extension OperationError {
    var explanation: String {
        switch self {
        case .notFound: L("The item no longer exists.")
        case .noPermission: L("You do not have the necessary permission.")
        case .protected: L("macOS protects this item. Allow Ammonite in System Settings under Privacy & Security > Full Disk Access and try again.")
        case .locked: L("The item is locked. Unlock it in the Info window of Finder first.")
        case .diskFull: L("There is not enough free space on the volume.")
        case .readOnlyVolume: L("The volume is read-only.")
        case .alreadyExists: L("An item with this name already exists.")
        case .invalidName: L("The name is empty, too long or contains a character that is not allowed.")
        case .intoItself: L("A folder cannot be moved or copied into itself.")
        case .noTrash: L("The volume has no Trash. Ammonite never deletes items permanently.")
        case .other(let reason): reason
        }
    }
}
