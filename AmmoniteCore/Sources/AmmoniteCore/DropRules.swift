import Darwin

/// Decides what happens to files that are dropped on a folder.
public enum DropRules {
    public enum Action: Sendable { case copy, move }

    /// Follows Finder: files are moved within a volume and copied to another one, unless modifier keys
    /// leave only one of the two. Returns `nil` when the drop makes no sense.
    public static func action(for sources: [String], onto folder: String, canCopy: Bool, canMove: Bool) -> Action? {
        guard !sources.isEmpty, !sources.contains(where: { folder == $0 || folder.hasPrefix($0 + "/") }) else { return nil }
        let action: Action
        switch (canCopy, canMove) {
        case (true, true): action = sources.allSatisfy { volume(of: $0) == volume(of: folder) } ? .move : .copy
        case (true, false): action = .copy
        case (false, true): action = .move
        case (false, false): return nil
        }
        // Moving files to where they are changes nothing.
        let parent = folder == "/" ? "/" : folder + "/"
        let areThere = sources.allSatisfy { $0.hasPrefix(parent) && !$0.dropFirst(parent.count).contains("/") }
        return action == .move && areThere ? nil : action
    }

    private static func volume(of path: String) -> dev_t? {
        var info = stat()
        return stat(path, &info) == 0 || lstat(path, &info) == 0 ? info.st_dev : nil
    }
}
