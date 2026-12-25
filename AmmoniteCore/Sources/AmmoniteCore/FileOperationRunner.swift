import Darwin
import Foundation

/// Performs one operation on the current thread.
///
/// Three rules keep user data safe:
/// - Copies are made in a staging folder and moved to their place when they are complete, so that a
///   cancelled or failed copy never leaves a partial file behind.
/// - Items are put in place with an exclusive rename that fails when the name is taken.
/// - Nothing is deleted. What has to go is moved to the Trash.
final class FileOperationRunner {
    typealias Resolver = (Conflict) -> ConflictDecision
    /// Moves an item to the Trash and returns its new path.
    typealias Trash = (String) throws -> String

    private let control: OperationControl
    private let resolve: Resolver
    private let trash: Trash
    private var result = OperationResult()
    private var standingChoice: ConflictDecision.Choice?

    private struct Cancelled: Error {}

    init(control: OperationControl, resolve: @escaping Resolver, trash: @escaping Trash = systemTrash) {
        self.control = control
        self.resolve = resolve
        self.trash = trash
    }

    static func systemTrash(_ path: String) throws -> String {
        var trashed: NSURL?
        try FileManager.default.trashItem(at: URL(filePath: path), resultingItemURL: &trashed)
        return trashed?.path ?? path
    }

    func run(_ operation: FileOperation) -> OperationResult {
        control.update { $0.started = .now }
        switch operation {
        case .copy(let sources, let folder):
            measure(sources)
            forEach(sources) { try transfer($0, to: folder, isMove: false, hasMore: $1) }
        case .move(let sources, let folder):
            measure(sources.filter { Self.info($0)?.st_dev != Self.device(folder) })
            forEach(sources) { try transfer($0, to: folder, isMove: true, hasMore: $1) }
        case .duplicate(let sources, let suffix):
            measure(sources)
            forEach(sources) { source, _ in
                let folder = Self.parent(source)
                try copy(source, to: Self.freePath(for: source, in: folder, suffix: suffix), replacing: false)
            }
        case .trash(let paths):
            forEach(paths) { path, _ in try moveToTrash(path) }
        case .rename(let path, let name):
            forEach([path]) { path, _ in try rename(path, to: name) }
        case .newFolder(let folder, let name):
            forEach([folder]) { folder, _ in
                let path = Self.join(folder, FileNames.free(name, orItself: true) { Self.exists(Self.join(folder, $0)) })
                guard mkdir(path, 0o777) == 0 else { throw OperationError(errno: errno) }
                result.changes.append(.created(path))
            }
        case .makeAlias(let sources, let suffix):
            forEach(sources) { source, _ in try makeAlias(of: source, suffix: suffix) }
        case .compress(let sources, let archiveName):
            forEach([sources.first ?? "/"]) { _, _ in try compress(sources, archiveName: archiveName) }
        case .revert(let changes):
            forEach(changes.reversed(), path: \.path) { change, _ in try revert(change) }
        }
        result.wasCancelled = control.isCancelled
        return result
    }

    private func forEach(_ paths: [String], _ body: (String, _ hasMore: Bool) throws -> Void) {
        forEach(paths, path: \.self, body)
    }

    /// Processes every item and records errors without stopping, until the operation is cancelled.
    private func forEach<Item>(
        _ items: [Item], path: KeyPath<Item, String>, _ body: (Item, _ hasMore: Bool) throws -> Void
    ) {
        for (index, item) in items.enumerated() {
            if control.isCancelled { return }
            do {
                try body(item, index < items.count - 1)
            } catch is Cancelled {
                return
            } catch {
                result.failures.append(OperationFailure(path: item[keyPath: path], error: OperationError(error)))
            }
        }
    }

    // MARK: Copy and move

    private func transfer(_ source: String, to folder: String, isMove: Bool, hasMore: Bool) throws {
        guard Self.exists(source) else { throw OperationError.notFound }
        let (realSource, realFolder) = (Self.real(source), Self.real(folder))
        guard realFolder != realSource, !realFolder.hasPrefix(realSource + "/") else { throw OperationError.intoItself }

        var destination = Self.join(folder, (source as NSString).lastPathComponent)
        var replaces = false
        if Self.isSame(source, destination) {
            // Moving an item to where it is changes nothing; copying it there makes a second one.
            if isMove { return }
            destination = Self.freePath(for: source, in: folder)
        } else if Self.exists(destination) {
            switch decide(Conflict(source: source, destination: destination, hasMore: hasMore)) {
            case .cancel:
                control.cancel()
                throw Cancelled()
            case .skip: return
            case .keepBoth: destination = Self.freePath(for: source, in: folder)
            case .replace:
                guard !realSource.hasPrefix(Self.real(destination) + "/") else { throw OperationError.intoItself }
                replaces = true
            }
        }

        if isMove, Self.info(source)?.st_dev == Self.device(folder) {
            try put(source, at: destination, replacing: replaces)
            result.changes.append(.moved(from: source, to: destination))
            return
        }
        let failures = result.failures.count
        try copy(source, to: destination, replacing: replaces)
        // The original stays when any part of it could not be copied.
        if isMove, result.failures.count == failures { try moveToTrash(source) }
    }

    private func decide(_ conflict: Conflict) -> ConflictDecision.Choice {
        if let standingChoice { return standingChoice }
        let decision = resolve(conflict)
        if decision.appliesToAll { standingChoice = decision.choice }
        return decision.choice
    }

    private func copy(_ source: String, to destination: String, replacing: Bool) throws {
        guard access(Self.parent(destination), W_OK) == 0 else { throw OperationError(errno: errno) }
        let staging = try StagingFolder(near: Self.parent(destination))
        defer { staging.remove() }
        let staged = Self.join(staging.path, (destination as NSString).lastPathComponent)
        try copyTree(source, to: staged)
        let protection = Protection(of: staged)
        Protection.remove(from: staged)
        try put(staged, at: destination, replacing: replacing)
        protection.apply(to: destination)
        result.changes.append(.created(destination))
    }

    /// Moves an item to its final place without ever overwriting anything.
    private func put(_ item: String, at destination: String, replacing: Bool) throws {
        guard replacing else { return try Self.moveExclusively(item, to: destination) }
        let replaced = try trash(destination)
        do {
            try Self.moveExclusively(item, to: destination)
        } catch {
            try? Self.moveExclusively(replaced, to: destination)
            throw error
        }
        result.changes.append(.trashed(from: destination, to: replaced))
    }

    private static func moveExclusively(_ source: String, to destination: String) throws {
        if renamex_np(source, destination, UInt32(RENAME_EXCL)) == 0 { return }
        // Some network and FAT volumes do not support the exclusive variant.
        guard errno == ENOTSUP else { throw moveError(source) }
        guard !exists(destination) else { throw OperationError.alreadyExists }
        guard Darwin.rename(source, destination) == 0 else { throw moveError(source) }
    }

    /// The reason why an item could not be moved; the system reports locked items like protected ones.
    private static func moveError(_ path: String) -> OperationError {
        let error = OperationError(errno: errno)
        let isLocked = (info(path)?.st_flags ?? 0) & UInt32(UF_IMMUTABLE | SF_IMMUTABLE) != 0
        return error == .protected && isLocked ? .locked : error
    }

    /// Copies a file or folder, as clones where the file system supports it.
    private func copyTree(_ source: String, to destination: String) throws {
        let isFolder = Self.isFolder(source)
        control.update { $0.currentName = (source as NSString).lastPathComponent }
        let context = CopyContext(control: control)
        let state = copyfile_state_alloc()
        defer { copyfile_state_free(state) }
        let callback: copyfile_callback_t = { what, stage, state, source, destination, context in
            Unmanaged<CopyContext>.fromOpaque(context!).takeUnretainedValue().handle(
                what: what, stage: stage, state: state, source: source.map { String(cString: $0) },
                destination: destination.map { String(cString: $0) }
            )
        }
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), Unmanaged.passUnretained(context).toOpaque())

        // Clones only keep access control lists when asked to.
        let flags = UInt32(COPYFILE_CLONE | COPYFILE_ACL) | (isFolder ? UInt32(COPYFILE_RECURSIVE) : 0)
        let status = withExtendedLifetime(context) { copyfile(source, destination, state, flags) }
        let code = errno
        if control.isCancelled { throw Cancelled() }
        if let error = context.fatalError { throw error }
        guard status == 0 else { throw OperationError(errno: code) }
        if !isFolder { context.finishFile(size: Self.size(source)) }
        result.failures += context.failures
    }

    /// Adds up the sizes in advance, so that the progress is meaningful.
    private func measure(_ paths: [String]) {
        var (total, items): (Int64, Int) = (0, 0)
        for path in paths {
            total += Self.size(path)
            items += Self.isFolder(path) ? 0 : 1
            guard Self.isFolder(path), let files = FileManager.default.enumerator(atPath: path) else { continue }
            while files.nextObject() != nil {
                if control.isCancelled { return }
                if files.fileAttributes?[.type] as? FileAttributeType != .typeDirectory { items += 1 }
                if files.fileAttributes?[.type] as? FileAttributeType == .typeRegular {
                    total += files.fileAttributes?[.size] as? Int64 ?? 0
                }
            }
        }
        control.update { ($0.totalBytes, $0.totalItems) = (total, items) }
    }

    // MARK: Other operations

    private func moveToTrash(_ path: String) throws {
        guard Self.exists(path) else { throw OperationError.notFound }
        do {
            result.changes.append(.trashed(from: path, to: try trash(path)))
        } catch {
            let isLocked = (Self.info(path)?.st_flags ?? 0) & UInt32(UF_IMMUTABLE | SF_IMMUTABLE) != 0
            throw isLocked ? OperationError.locked : error
        }
    }

    private func rename(_ path: String, to name: String) throws {
        guard FileNames.isValid(name) else { throw OperationError.invalidName }
        let destination = Self.join(Self.parent(path), name)
        guard destination != path else { return }
        if Self.isSame(path, destination) {
            // Only the case changes on a volume that ignores it.
            guard Darwin.rename(path, destination) == 0 else { throw Self.moveError(path) }
        } else {
            try Self.moveExclusively(path, to: destination)
        }
        result.changes.append(.moved(from: path, to: destination))
    }

    private func makeAlias(of source: String, suffix: String) throws {
        let url = URL(filePath: source)
        let data = try url.bookmarkData(options: .suitableForBookmarkFile)
        let destination = Self.freePath(for: source, in: Self.parent(source), suffix: suffix)
        try URL.writeBookmarkData(data, to: URL(filePath: destination))
        result.changes.append(.created(destination))
    }

    private func compress(_ sources: [String], archiveName: String) throws {
        guard let first = sources.first else { return }
        let folder = Self.parent(first)
        let staging = try StagingFolder(near: folder)
        defer { staging.remove() }
        // shortcut: the items are copied together first, which is free on APFS; archive them one by one
        // if compressing on other file systems turns out to matter.
        let content = Self.join(staging.path, "content")
        guard mkdir(content, 0o700) == 0 else { throw OperationError(errno: errno) }
        for source in sources {
            let name = FileNames.free((source as NSString).lastPathComponent, orItself: true) {
                Self.exists(Self.join(content, $0))
            }
            try copyTree(source, to: Self.join(content, name))
        }

        let archive = Self.join(staging.path, "archive.zip")
        control.update { $0.currentName = archiveName }
        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--sequesterRsrc", content, archive]
        // A file, because a pipe that nobody reads while the tool runs blocks it when it is full.
        let errors = Self.join(staging.path, "errors")
        FileManager.default.createFile(atPath: errors, contents: nil)
        ditto.standardError = FileHandle(forWritingAtPath: errors)
        try ditto.run()
        while ditto.isRunning {
            if control.isCancelled { ditto.terminate() }
            usleep(20_000)
        }
        if control.isCancelled { throw Cancelled() }
        guard ditto.terminationStatus == 0 else {
            let message = (try? String(contentsOfFile: errors, encoding: .utf8)) ?? ""
            throw OperationError.other(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let destination = Self.join(folder, FileNames.free(archiveName, orItself: true) { Self.exists(Self.join(folder, $0)) })
        try Self.moveExclusively(archive, to: destination)
        result.changes.append(.created(destination))
    }

    /// Undoes one change. The changes this makes undo it in turn, which is what redo needs.
    private func revert(_ change: Change) throws {
        switch change {
        case .created(let path): try moveToTrash(path)
        case .moved(let origin, let path):
            if Self.isSame(origin, path) {
                guard Darwin.rename(path, origin) == 0 else { throw OperationError(errno: errno) }
            } else {
                try Self.moveExclusively(path, to: origin)
            }
            result.changes.append(.moved(from: path, to: origin))
        case .trashed(let origin, let path):
            try Self.moveExclusively(path, to: origin)
            result.changes.append(.created(origin))
        }
    }

    // MARK: Paths

    private static func parent(_ path: String) -> String { (path as NSString).deletingLastPathComponent }

    private static func join(_ folder: String, _ name: String) -> String { folder == "/" ? "/" + name : folder + "/" + name }

    private static func info(_ path: String) -> stat? {
        var info = stat()
        return lstat(path, &info) == 0 ? info : nil
    }

    private static func exists(_ path: String) -> Bool { info(path) != nil }
    private static func size(_ path: String) -> Int64 { info(path).flatMap { $0.st_mode & S_IFMT == S_IFREG ? $0.st_size : nil } ?? 0 }
    private static func isFolder(_ path: String) -> Bool { info(path).map { $0.st_mode & S_IFMT == S_IFDIR } ?? false }

    /// The volume that new items in a folder end up on, also behind a symbolic link.
    fileprivate static func device(_ folder: String) -> dev_t? {
        var info = stat()
        return stat(folder, &info) == 0 ? info.st_dev : nil
    }

    private static func isSame(_ first: String, _ second: String) -> Bool {
        guard let first = info(first), let second = info(second) else { return false }
        return first.st_dev == second.st_dev && first.st_ino == second.st_ino
    }

    /// The path without symbolic links in its parent folders.
    private static func real(_ path: String) -> String {
        guard let resolved = realpath(parent(path), nil) else { return path }
        defer { free(resolved) }
        return path == "/" ? "/" : join(String(cString: resolved), (path as NSString).lastPathComponent)
    }

    private static func freePath(for source: String, in folder: String, suffix: String? = nil) -> String {
        let isPlainFolder = isFolder(source)
            && (try? URL(filePath: source).resourceValues(forKeys: [.isPackageKey]))?.isPackage != true
        let name = FileNames.free((source as NSString).lastPathComponent, suffix: suffix, isFolder: isPlainFolder) {
            exists(join(folder, $0))
        }
        return join(folder, name)
    }
}

extension FileNames {
    /// Returns the name itself when it is free.
    static func free(_ name: String, orItself: Bool, exists: (String) -> Bool) -> String {
        exists(name) ? free(name, isFolder: false, exists: exists) : name
    }
}

/// Receives the callbacks of `copyfile`.
private final class CopyContext {
    private let control: OperationControl
    private(set) var failures: [OperationFailure] = []
    /// An error that makes it pointless to continue with the other files.
    private(set) var fatalError: OperationError?
    private var finishedBytes: Int64

    init(control: OperationControl) {
        self.control = control
        finishedBytes = control.progress.completedBytes
    }

    func finishFile(size: Int64) {
        finishedBytes += size
        control.update {
            $0.completedBytes = finishedBytes
            $0.completedItems += 1
        }
    }

    func handle(what: Int32, stage: Int32, state: copyfile_state_t?, source: String?, destination: String?) -> Int32 {
        let code = errno
        if control.isCancelled { return COPYFILE_QUIT }
        if stage == COPYFILE_ERR {
            let error = OperationError(errno: code)
            if error == .diskFull {
                fatalError = error
                return COPYFILE_QUIT
            }
            failures.append(OperationFailure(path: source ?? "", error: error))
            return COPYFILE_SKIP
        }
        // A copied folder has its final permissions already, but it still has to be filled.
        if what == COPYFILE_RECURSE_DIR, stage == COPYFILE_FINISH, let destination {
            chmod(destination, 0o700)
        } else if what == COPYFILE_COPY_DATA, stage == COPYFILE_PROGRESS {
            var copied: off_t = 0
            copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
            control.update { $0.completedBytes = finishedBytes + copied }
        } else if what == COPYFILE_RECURSE_FILE, stage == COPYFILE_FINISH, let source {
            var info = stat()
            finishFile(size: lstat(source, &info) == 0 && info.st_mode & S_IFMT == S_IFREG ? info.st_size : 0)
        }
        return COPYFILE_CONTINUE
    }
}

/// Attributes that keep an item from being moved or filled: missing write permission of a folder, the
/// lock of Finder and access control lists, which for example the Documents folder has.
private struct Protection {
    private let mode: mode_t
    private let flags: UInt32
    private let accessList: acl_t?

    init(of path: String) {
        var info = stat()
        lstat(path, &info)
        (mode, flags) = (info.st_mode, info.st_flags)
        accessList = acl_get_link_np(path, ACL_TYPE_EXTENDED)
    }

    func apply(to path: String) {
        if mode & S_IFMT == S_IFDIR { chmod(path, mode & 0o7777) }
        if let accessList {
            acl_set_link_np(path, ACL_TYPE_EXTENDED, accessList)
            acl_free(UnsafeMutableRawPointer(accessList))
        }
        if flags != 0 { lchflags(path, flags) }
    }

    static func remove(from path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        if info.st_flags & UInt32(UF_IMMUTABLE | UF_APPEND) != 0 { lchflags(path, 0) }
        if let accessList = acl_get_link_np(path, ACL_TYPE_EXTENDED) {
            acl_free(UnsafeMutableRawPointer(accessList))
            let empty = acl_init(0)
            acl_set_link_np(path, ACL_TYPE_EXTENDED, empty)
            acl_free(UnsafeMutableRawPointer(empty))
        }
        if info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o700 != 0o700 { chmod(path, info.st_mode & 0o7777 | 0o700) }
    }
}

/// A temporary folder on the same volume as a destination.
public struct StagingFolder: Sendable {
    public let path: String

    public init(near folder: String) throws {
        if let url = try? FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask,
            appropriateFor: URL(filePath: folder, directoryHint: .isDirectory), create: true
        ), FileOperationRunner.device(url.path) == FileOperationRunner.device(folder) {
            path = url.path
            return
        }
        // Volumes without a place for temporary items, such as some network shares.
        path = folder + "/.ammonite-" + UUID().uuidString
        guard mkdir(path, 0o700) == 0 else { throw OperationError(errno: errno) }
    }

    /// The only place in the app that deletes anything: files that it created itself.
    public func remove() {
        let files = FileManager.default
        if (try? files.removeItem(atPath: path)) != nil { return }
        // Copies of read-only folders and locked files have to be unlocked first.
        for case let name as String in files.enumerator(atPath: path) ?? .init() {
            Protection.remove(from: path + "/" + name)
        }
        try? files.removeItem(atPath: path)
    }
}
