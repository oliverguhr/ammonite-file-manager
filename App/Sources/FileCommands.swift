import AmmoniteCore
import AppKit
import Synchronization

/// The commands that change files.
extension BrowserWindowController {
    private var selectedPaths: [String] { area.selectedEntries.map(\.path) }

    /// Runs an operation, updates the view without waiting for the file system events and selects the
    /// result.
    @discardableResult
    private func perform(_ operation: FileOperation, selectsResult: Bool = true) async -> OperationResult {
        let folder = path
        let result = await OperationCenter.shared.perform(operation, in: window)
        guard folder == path, !result.changes.isEmpty else { return result }
        if selectsResult { area.select(result.resultingPaths) }
        await area.folder.refresh(changed: nil)
        return result
    }

    @objc func newFolder(_ sender: Any?) {
        Task {
            let result = await perform(.newFolder(in: path, name: L("untitled folder")))
            if let path = result.resultingPaths.first { area.beginRenaming(path) }
        }
    }

    @objc func renameSelection(_ sender: Any?) {
        if let entry = area.selectedEntries.first { area.beginRenaming(entry.path) }
    }

    func rename(_ entry: FileEntry, to name: String) {
        Task { await perform(.rename(entry.path, to: name)) }
    }

    @objc func duplicateSelection(_ sender: Any?) {
        Task { await perform(.duplicate(selectedPaths, suffix: L("copy"))) }
    }

    @objc func makeAlias(_ sender: Any?) {
        Task { await perform(.makeAlias(selectedPaths, suffix: L("alias"))) }
    }

    @objc func compressSelection(_ sender: Any?) {
        let paths = selectedPaths
        let name = paths.count == 1 ? paths[0].lastComponent : L("Archive")
        Task { await perform(.compress(paths, archiveName: name + ".zip")) }
    }

    @objc func moveToTrash(_ sender: Any?) {
        Task { await perform(.trash(selectedPaths), selectsResult: false) }
    }

    // MARK: Clipboard

    @objc func copy(_ sender: Any?) { FileClipboard.shared.write(selectedPaths, isCut: false) }

    @objc func cut(_ sender: Any?) { FileClipboard.shared.write(selectedPaths, isCut: true) }

    @objc func paste(_ sender: Any?) { paste(isMove: FileClipboard.shared.isCut) }

    @objc func moveItemsHere(_ sender: Any?) { paste(isMove: true) }

    private func paste(isMove: Bool) {
        let paths = FileClipboard.shared.paths
        guard !paths.isEmpty else { return }
        Task {
            let result = await perform(isMove ? .move(paths, to: path) : .copy(paths, to: path))
            if isMove, !result.changes.isEmpty { FileClipboard.shared.clearAfterMoving() }
        }
    }

    // MARK: Drag and drop

    /// Copies or moves dropped files into a folder.
    func receive(_ info: NSDraggingInfo, in folder: String, isMove: Bool) {
        let paths = info.paths
        if paths.isEmpty { return receive(info.promises, in: folder) }
        Task { await perform(isMove ? .move(paths, to: folder) : .copy(paths, to: folder), selectsResult: folder == path) }
    }

    /// Other apps write promised files on their own, so they go to a staging folder first. Otherwise
    /// they could overwrite something.
    private func receive(_ promises: [NSFilePromiseReceiver], in folder: String) {
        Task {
            guard let staging = try? StagingFolder(near: folder) else { return NSSound.beep() }
            defer { staging.remove() }
            var paths: [String] = []
            for promise in promises {
                paths += await withCheckedContinuation { continuation in
                    // Called once for every file, on this queue.
                    let received = Mutex<(paths: [String], count: Int)>(([], 0))
                    let expected = max(promise.fileTypes.count, 1)
                    promise.receivePromisedFiles(
                        atDestination: URL(filePath: staging.path, directoryHint: .isDirectory), operationQueue: OperationQueue()
                    ) { url, error in
                        let paths = received.withLock { state in
                            state.count += 1
                            if error == nil { state.paths.append(url.path) }
                            return state.count == expected ? state.paths : nil
                        }
                        if let paths { continuation.resume(returning: paths) }
                    }
                }
            }
            if !paths.isEmpty { await perform(.copy(paths, to: folder), selectsResult: folder == path) }
        }
    }

    /// Whether a command that changes files makes sense right now; `nil` for all other commands.
    func isFileCommandEnabled(_ action: Selector?) -> Bool? {
        switch action {
        case #selector(newFolder): area.folder.error == nil
        case #selector(renameSelection): area.selection.selected.count == 1
        case #selector(duplicateSelection), #selector(makeAlias), #selector(compressSelection), #selector(moveToTrash),
             #selector(copy(_:)), #selector(cut(_:)):
            !area.selection.selected.isEmpty
        case #selector(paste(_:)), #selector(moveItemsHere): FileClipboard.shared.hasFiles && area.folder.error == nil
        default: nil
        }
    }
}

/// Edits the text of all text fields in a window. It has an undo history of its own, so that undoing
/// text does not mix with undoing file operations.
final class FieldEditor: NSTextView {
    private let textUndoManager = UndoManager()
    override var undoManager: UndoManager? { textUndoManager }
}
