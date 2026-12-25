/// The folders that a person put into the sidebar, in their order.
// shortcut: folders are remembered by path, so a renamed folder has to be added again; store bookmarks
// when that becomes a nuisance.
public struct Favorites: Equatable, Sendable {
    public private(set) var paths: [String]

    public init(_ paths: [String]) { self.paths = paths }

    /// Adds folders before the given position. Folders that are already in the list move there.
    public mutating func insert(_ new: [String], at index: Int) {
        let position = index - paths.prefix(index).count(where: new.contains)
        paths.removeAll(where: new.contains)
        paths.insert(contentsOf: new, at: min(max(position, 0), paths.count))
    }

    public mutating func remove(_ path: String) { paths.removeAll { $0 == path } }
}
