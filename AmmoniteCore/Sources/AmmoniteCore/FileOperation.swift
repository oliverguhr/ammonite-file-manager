import Foundation

/// Something that changes files. All paths are absolute.
public enum FileOperation: Sendable {
    case copy([String], to: String)
    case move([String], to: String)
    /// The suffix is the localized word that marks a copy, for example "copy".
    case duplicate([String], suffix: String)
    case trash([String])
    case rename(String, to: String)
    case newFolder(in: String, name: String)
    case makeAlias([String], suffix: String)
    case compress([String], archiveName: String)
    /// Undoes changes that an earlier operation reported.
    case revert([Change])

    /// Whether the operation can take long and therefore waits for others of its kind.
    public var isTransfer: Bool {
        switch self {
        case .copy, .move, .duplicate, .compress: true
        case .trash, .rename, .newFolder, .makeAlias, .revert: false
        }
    }
}

/// One step that an operation made on disk, with everything needed to undo it.
public enum Change: Equatable, Sendable {
    case created(String)
    case moved(from: String, to: String)
    /// `to` is the place in the Trash.
    case trashed(from: String, to: String)

    /// The path under which a person knows the item.
    var path: String {
        switch self {
        case .created(let path), .moved(_, let path), .trashed(let path, _): path
        }
    }
}

/// Why one item could not be processed.
public enum OperationError: Error, Equatable, Sendable {
    case notFound
    case noPermission
    /// macOS privacy protection denied the access; Full Disk Access solves this.
    case protected
    /// The item is locked in Finder.
    case locked
    case diskFull
    case readOnlyVolume
    case alreadyExists
    case invalidName
    /// A folder cannot be copied or moved into itself or replace a folder that contains it.
    case intoItself
    /// The volume has no Trash. Nothing is deleted in this case.
    case noTrash
    case other(String)

    init(errno code: Int32) {
        self = switch code {
        case ENOENT: .notFound
        case EACCES: .noPermission
        case EPERM: .protected
        case ENOSPC, EDQUOT: .diskFull
        case EROFS: .readOnlyVolume
        case EEXIST, ENOTEMPTY: .alreadyExists
        case EINVAL: .intoItself
        case ENAMETOOLONG, EILSEQ: .invalidName
        default: .other(String(cString: strerror(code)))
        }
    }

    init(_ error: any Error) {
        if let error = error as? OperationError {
            self = error
            return
        }
        let error = error as NSError
        if let posix = ([error] + error.underlyingErrors as [NSError]).first(where: { $0.domain == NSPOSIXErrorDomain }) {
            self.init(errno: Int32(posix.code))
            return
        }
        self = switch CocoaError.Code(rawValue: error.code) {
        case .fileNoSuchFile, .fileReadNoSuchFile: .notFound
        case .fileReadNoPermission, .fileWriteNoPermission: .noPermission
        case .fileWriteOutOfSpace: .diskFull
        case .fileWriteVolumeReadOnly: .readOnlyVolume
        case .fileWriteFileExists: .alreadyExists
        case .featureUnsupported: .noTrash
        default: .other(error.localizedDescription)
        }
    }
}

public struct OperationFailure: Equatable, Sendable {
    public let path: String
    public let error: OperationError
}

public struct OperationResult: Sendable {
    /// What was done, in this order.
    public internal(set) var changes: [Change] = []
    /// What could not be done. The other items are processed nevertheless.
    public internal(set) var failures: [OperationFailure] = []
    public internal(set) var wasCancelled = false
    /// The items that exist now because of the operation, to select them.
    public var resultingPaths: [String] {
        changes.compactMap { change in
            switch change {
            case .created(let path), .moved(_, let path): path
            case .trashed: nil
            }
        }
    }
}

/// An item with the same name exists at the destination.
public struct Conflict: Sendable {
    public let source: String
    public let destination: String
    /// Whether more items follow, so that applying the decision to all of them makes sense.
    public let hasMore: Bool
}

public struct ConflictDecision: Sendable {
    public enum Choice: Sendable { case replace, skip, keepBoth, cancel }
    public let choice: Choice
    public let appliesToAll: Bool

    public init(_ choice: Choice, appliesToAll: Bool = false) {
        self.choice = choice
        self.appliesToAll = appliesToAll
    }
}
