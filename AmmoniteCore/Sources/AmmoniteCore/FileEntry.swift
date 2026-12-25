import Foundation
import Synchronization

/// One file or folder as it is shown in a file view.
public struct FileEntry: Equatable, Sendable, Identifiable {
    /// The absolute path.
    public let path: String
    /// The name on disk.
    public let name: String
    public let isDirectory: Bool
    /// A folder that is presented as a file, such as an app.
    public let isPackage: Bool
    public let isHidden: Bool
    public let isSymbolicLink: Bool
    /// A file made by Finder that leads to another item, or a symbolic link.
    public let isAlias: Bool
    /// The size of a file in bytes; `nil` for folders and packages.
    public let size: Int64?
    public let modified: Date?

    public var id: String { path }
    /// A folder whose contents can be shown. Packages count as files.
    public var isFolder: Bool { isDirectory && !isPackage }
    public var url: URL { URL(filePath: path, directoryHint: isDirectory ? .isDirectory : .notDirectory) }

    public init(
        path: String, isDirectory: Bool = false, isPackage: Bool = false, isHidden: Bool = false,
        isSymbolicLink: Bool = false, isAlias: Bool = false, size: Int64? = nil, modified: Date? = nil
    ) {
        self.path = path
        self.name = (path as NSString).lastPathComponent
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isHidden = isHidden
        self.isSymbolicLink = isSymbolicLink
        self.isAlias = isAlias
        self.size = size
        self.modified = modified
    }

    /// The localized description of the file type, the same text that Finder shows.
    public var kind: String {
        let fileExtension = (name as NSString).pathExtension.lowercased()
        // Without an extension the kind depends on the contents, so it cannot be shared.
        let key = isFolder ? "/" : isAlias ? "@" : fileExtension.isEmpty ? nil : fileExtension
        if let key, let known = Self.kinds.withLock({ $0[key] }) { return known }
        let values = try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey])
        guard let kind = values?.localizedTypeDescription else { return "" }
        if let key { Self.kinds.withLock { $0[key] = kind } }
        return kind
    }

    private static let kinds = Mutex<[String: String]>([:])
}
