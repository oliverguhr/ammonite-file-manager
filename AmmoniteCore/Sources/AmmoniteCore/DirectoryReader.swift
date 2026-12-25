import Foundation

/// Why the contents of a folder cannot be shown.
public enum DirectoryError: Error, Equatable, Sendable {
    case notFound
    case notAFolder
    /// macOS privacy protection denied the access; Full Disk Access solves this.
    case protected
    /// The file permissions deny the access.
    case noPermission
    case other(String)
}

public enum DirectoryReader {
    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey, .isAliasFileKey, .fileSizeKey,
        .contentModificationDateKey,
    ]

    /// Reads all entries of a folder, including hidden ones, in no particular order.
    public static func read(_ path: String) throws(DirectoryError) -> [FileEntry] {
        // opendir reports the precise reason, which Foundation hides.
        guard let directory = opendir(path) else {
            switch errno {
            case ENOENT: throw .notFound
            case ENOTDIR: throw .notAFolder
            case EPERM: throw .protected
            case EACCES: throw .noPermission
            default: throw .other(String(cString: strerror(errno)))
            }
        }
        closedir(directory)

        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                // Foundation does not list a folder through a symbolic link to it.
                at: URL(filePath: path, directoryHint: .isDirectory).resolvingSymlinksInPath(),
                includingPropertiesForKeys: Array(keys)
            )
        } catch {
            throw .other(error.localizedDescription)
        }
        // The entries keep the path that was asked for.
        let prefix = path == "/" ? "/" : path + "/"
        return urls.map { entry(at: $0, path: prefix + $0.lastPathComponent) }
    }

    /// Reads a single entry, or returns `nil` when it does not exist.
    public static func entry(_ path: String) -> FileEntry? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return entry(at: URL(filePath: path), path: path)
    }

    private static func entry(at url: URL, path: String) -> FileEntry {
        // An entry that vanished in the meantime has no values; the next refresh removes it.
        let values = try? url.resourceValues(forKeys: keys)
        let isDirectory = values?.isDirectory ?? false
        return FileEntry(
            path: path,
            isDirectory: isDirectory,
            isPackage: values?.isPackage ?? false,
            isHidden: values?.isHidden ?? false,
            isSymbolicLink: values?.isSymbolicLink ?? false,
            isAlias: values?.isAliasFile ?? false,
            size: isDirectory ? nil : values?.fileSize.map(Int64.init),
            modified: values?.contentModificationDate
        )
    }
}
