import Foundation

/// Interprets the text that a person types or pastes into the path bar.
public enum PathInput {
    /// Where an input leads: a folder, and the entry to select in it when the input names a file.
    public struct Destination: Equatable, Sendable {
        public let folder: String
        public let selection: String?
    }

    /// Returns `nil` when the input does not name an existing file or folder.
    public static func destination(for text: String, relativeTo folder: String) -> Destination? {
        guard let path = existingPath(for: text, relativeTo: folder) else { return nil }
        var isDirectory: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
        let isPackage = (try? URL(filePath: path).resourceValues(forKeys: [.isPackageKey]))?.isPackage ?? false
        if isDirectory.boolValue, !isPackage || text.hasSuffix("/") {
            return Destination(folder: path, selection: nil)
        }
        return Destination(folder: (path as NSString).deletingLastPathComponent, selection: path)
    }

    private static func existingPath(for text: String, relativeTo folder: String) -> String? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for quote in ["\"", "'"] where text.count > 1 && text.hasPrefix(quote) && text.hasSuffix(quote) {
            text = String(text.dropFirst().dropLast())
        }
        if text.hasPrefix("file://"), let url = URL(string: text) { text = url.path(percentEncoded: false) }
        guard !text.isEmpty else { return nil }
        // Paths copied from a shell can contain escaped characters.
        let unescaped = text.replacing(/\\(.)/) { $0.1 }
        return [text, unescaped].map { absolute($0, relativeTo: folder) }
            .first { FileManager.default.fileExists(atPath: $0) }
    }

    /// Expands the tilde and resolves relative paths, `.` and `..`, but no symbolic links.
    static func absolute(_ text: String, relativeTo folder: String) -> String {
        let expanded = (text as NSString).expandingTildeInPath
        let full = expanded.hasPrefix("/") ? expanded : folder + "/" + expanded
        var components: [Substring] = []
        for component in full.split(separator: "/") where component != "." {
            if component == ".." { _ = components.popLast() } else { components.append(component) }
        }
        return "/" + components.joined(separator: "/")
    }
}

/// Completes folder names in the path bar with the Tab key.
///
/// The first Tab completes as far as the name is unambiguous. When it is ambiguous, further Tabs step
/// through the candidates.
public struct PathCompleter: Sendable {
    private var candidates: [String] = []
    private var index = 0
    private var lastResult: String?

    public init() {}

    /// Returns the completed text, or `nil` when nothing matches.
    public mutating func complete(_ text: String, relativeTo folder: String) -> String? {
        if text == lastResult, candidates.count > 1 {
            defer { index = (index + 1) % candidates.count }
            lastResult = candidates[index]
            return lastResult
        }
        if text == "~" { return remember("~/", []) }

        let split = text.lastIndex(of: "/").map { text.index(after: $0) } ?? text.startIndex
        let parent = String(text[..<split])
        let prefix = String(text[split...])
        let directory = parent.isEmpty ? folder : PathInput.absolute(parent, relativeTo: folder)
        let names = Self.folders(in: directory)
            .filter { !$0.hasPrefix(".") || prefix.hasPrefix(".") }
            .filter { prefix.isEmpty || $0.range(of: prefix, options: [.anchored, .caseInsensitive]) != nil }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        guard let first = names.first else { return nil }
        if names.count == 1 { return remember(parent + first + "/", []) }

        let common = names.dropFirst().reduce(first) { $0.commonPrefix(with: $1, options: .caseInsensitive) }
        return remember(parent + (common.count > prefix.count ? common : prefix), names.map { parent + $0 })
    }

    private mutating func remember(_ result: String, _ newCandidates: [String]) -> String {
        candidates = newCandidates
        index = 0
        lastResult = result
        return result
    }

    private static func folders(in directory: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
        return names.filter { name in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: directory + "/" + name, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }
    }
}
