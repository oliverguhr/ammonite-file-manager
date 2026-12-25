import Foundation

public enum SortKey: String, Codable, CaseIterable, Sendable {
    case name, modified, size, kind
}

/// Decides which entries of a folder are shown and in which order.
public struct ListingOptions: Equatable, Sendable {
    public var sortKey: SortKey
    public var ascending: Bool
    public var foldersFirst: Bool
    public var showHidden: Bool
    /// Only entries whose name contains this text are shown.
    public var filter: String

    public init(
        sortKey: SortKey = .name, ascending: Bool = true, foldersFirst: Bool = true,
        showHidden: Bool = false, filter: String = ""
    ) {
        self.sortKey = sortKey
        self.ascending = ascending
        self.foldersFirst = foldersFirst
        self.showHidden = showHidden
        self.filter = filter
    }

    public func arrange(_ entries: [FileEntry]) -> [FileEntry] {
        let shown = entries.filter { entry in
            (showHidden || !entry.isHidden)
                && (filter.isEmpty || entry.name.localizedStandardContains(filter))
        }
        switch sortKey {
        case .name: return sort(shown) { _ in 0 }
        case .modified: return sort(shown) { $0.modified ?? .distantPast }
        case .size: return sort(shown) { $0.size ?? -1 }
        case .kind:
            // The kind is looked up once per entry, not once per comparison.
            let kinds = Dictionary(shown.map { ($0.path, $0.kind.lowercased()) }) { first, _ in first }
            return sort(shown) { kinds[$0.path]! }
        }
    }

    /// Sorts by a value, then by name the way Finder does. Folders stay on top in both directions.
    private func sort<Value: Comparable>(_ entries: [FileEntry], by value: (FileEntry) -> Value) -> [FileEntry] {
        entries.sorted { left, right in
            if foldersFirst, left.isFolder != right.isFolder { return left.isFolder }
            let (first, second) = ascending ? (left, right) : (right, left)
            let (firstValue, secondValue) = (value(first), value(second))
            if firstValue != secondValue { return firstValue < secondValue }
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }
    }
}
