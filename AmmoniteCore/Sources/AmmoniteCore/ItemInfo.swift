import Foundation

/// The details that the info window shows.
public struct ItemInfo: Sendable {
    public let kind: String
    public let created: Date?
    public let modified: Date?
    public let opened: Date?
    public let owner: String
    public let group: String
    /// In the notation of `ls`, for example "rwxr-xr-x".
    public let permissions: String
    public let isLocked: Bool
    /// Where a symbolic link leads to.
    public let linkDestination: String?

    public init?(path: String) {
        guard let entry = DirectoryReader.entry(path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        let values = try? URL(filePath: path).resourceValues(forKeys: [.contentAccessDateKey, .creationDateKey])
        kind = entry.kind
        created = values?.creationDate
        modified = entry.modified
        opened = values?.contentAccessDate
        owner = attributes[.ownerAccountName] as? String ?? "\(attributes[.ownerAccountID] ?? "")"
        group = attributes[.groupOwnerAccountName] as? String ?? "\(attributes[.groupOwnerAccountID] ?? "")"
        permissions = Self.text(for: attributes[.posixPermissions] as? Int ?? 0)
        isLocked = attributes[.immutable] as? Bool ?? false
        linkDestination = entry.isSymbolicLink ? try? FileManager.default.destinationOfSymbolicLink(atPath: path) : nil
    }

    static func text(for mode: Int) -> String {
        String((0..<9).map { bit in
            mode & (0o400 >> bit) == 0 ? "-" : ["r", "w", "x"][bit % 3]
        })
    }

    /// Adds up the sizes of files and of everything inside of folders. Returns `nil` when the task is
    /// cancelled.
    @concurrent
    public static func size(of paths: [String]) async -> (bytes: Int64, items: Int)? {
        var (bytes, items): (Int64, Int) = (0, 0)
        for path in paths {
            var info = stat()
            guard lstat(path, &info) == 0 else { continue }
            guard info.st_mode & S_IFMT == S_IFDIR else {
                bytes += info.st_size
                continue
            }
            guard let files = FileManager.default.enumerator(atPath: path) else { continue }
            while files.nextObject() != nil {
                if Task.isCancelled { return nil }
                items += 1
                let attributes = files.fileAttributes
                if attributes?[.type] as? FileAttributeType == .typeRegular {
                    bytes += attributes?[.size] as? Int64 ?? 0
                }
            }
        }
        return Task.isCancelled ? nil : (bytes, items)
    }
}
