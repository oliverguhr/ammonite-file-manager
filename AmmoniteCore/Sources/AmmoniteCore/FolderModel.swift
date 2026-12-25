import Foundation

/// An entry in the tree of a `FolderModel`. The same object represents the same path across refreshes.
@MainActor
public final class FileNode {
    public fileprivate(set) var entry: FileEntry
    /// The visible children; empty unless the folder is expanded.
    public fileprivate(set) var children: [FileNode] = []
    public fileprivate(set) var isExpanded = false

    fileprivate init(_ entry: FileEntry) { self.entry = entry }
}

/// The contents of one folder, including subfolders that are expanded in place.
///
/// Reading and sorting happen off the main thread; the results are published on it.
@MainActor
public final class FolderModel {
    public let path: String
    public private(set) var roots: [FileNode] = []
    /// All visible entries from top to bottom, including those in expanded folders.
    public private(set) var visible: [FileNode] = []
    public private(set) var isLoading = true
    public private(set) var error: DirectoryError?
    public private(set) var options: ListingOptions
    /// Called after every change of the visible entries.
    public var onChange: (() -> Void)?

    /// The unsorted entries of the folder and of all expanded subfolders by path.
    private var listings: [String: [FileEntry]] = [:]
    private var nodes: [String: FileNode] = [:]
    private var version = 0
    private var pendingRefresh: Set<String> = []
    private var isRefreshing = false

    public init(path: String, options: ListingOptions) {
        self.path = path
        self.options = options
    }

    public func node(_ path: String) -> FileNode? { nodes[path] }

    public func load() async {
        await read([path])
    }

    public func setOptions(_ newOptions: ListingOptions) async {
        guard newOptions != options else { return }
        options = newOptions
        await rebuild()
    }

    public func expand(_ node: FileNode) async {
        guard node.entry.isFolder, listings[node.entry.path] == nil else { return }
        await read([node.entry.path])
    }

    public func collapse(_ node: FileNode) async {
        let folder = node.entry.path
        listings = listings.filter { $0.key != folder && !$0.key.hasPrefix(folder + "/") }
        await rebuild()
    }

    /// Reads the folders again that are affected by changes on disk; `nil` means everything.
    public func refresh(changed: Set<String>?) async {
        if let changed {
            // A change inside a folder also changes the date that its parent shows for it.
            let affected = changed.union(changed.map { ($0 as NSString).deletingLastPathComponent })
            pendingRefresh.formUnion(affected.filter { listings[$0] != nil || $0 == path })
        } else {
            pendingRefresh.formUnion(listings.keys)
            pendingRefresh.insert(path)
        }
        guard !isRefreshing else { return }
        isRefreshing = true
        while !pendingRefresh.isEmpty {
            let folders = pendingRefresh
            pendingRefresh = []
            await read(folders)
        }
        isRefreshing = false
    }

    private func read(_ folders: Set<String>) async {
        let results = await Task.detached(priority: .userInitiated) {
            folders.map { folder in
                (folder, Result { () throws(DirectoryError) in try DirectoryReader.read(folder) })
            }
        }.value
        for (folder, result) in results {
            if folder == path {
                error = if case .failure(let error) = result { error } else { nil }
            }
            listings[folder] = try? result.get()
        }
        await rebuild()
    }

    /// Sorts and filters all listings and publishes the result, unless a newer change overtakes it.
    private func rebuild() async {
        version += 1
        let (current, listings, options, root) = (version, listings, options, path)
        let arranged = await Task.detached(priority: .userInitiated) {
            // The filter applies to the folder itself, not to the contents of expanded subfolders.
            var unfiltered = options
            unfiltered.filter = ""
            return Dictionary(uniqueKeysWithValues: listings.map { folder, entries in
                (folder, (folder == root ? options : unfiltered).arrange(entries))
            })
        }.value
        guard current == version else { return }

        let oldNodes = nodes
        nodes = [:]
        visible = []
        func build(_ folder: String) -> [FileNode] {
            (arranged[folder] ?? []).map { entry in
                let node = oldNodes[entry.path] ?? FileNode(entry)
                node.entry = entry
                nodes[entry.path] = node
                visible.append(node)
                node.isExpanded = entry.isFolder && arranged[entry.path] != nil
                node.children = node.isExpanded ? build(entry.path) : []
                return node
            }
        }
        roots = build(path)
        isLoading = listings[path] == nil && error == nil
        onChange?()
    }
}
