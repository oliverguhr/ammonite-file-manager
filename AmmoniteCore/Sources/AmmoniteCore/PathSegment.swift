import Foundation

/// One clickable part of the path bar.
public struct PathSegment: Equatable, Sendable {
    public let name: String
    public let path: String

    /// Splits an absolute path into its segments, starting with the root folder.
    public static func segments(of path: String) -> [PathSegment] {
        var result = [PathSegment(name: "/", path: "/")]
        var current = ""
        for component in path.split(separator: "/") {
            current += "/" + component
            result.append(PathSegment(name: String(component), path: current))
        }
        return result
    }

    /// Returns the range of middle segments to hide so that the rest fits into `available`.
    ///
    /// The first and the last segment are never hidden. An empty range means everything fits.
    /// `widths` include the separator that follows each segment.
    public static func hiddenRange(widths: [CGFloat], ellipsis: CGFloat, available: CGFloat) -> Range<Int> {
        var total = widths.reduce(0, +)
        guard total > available, widths.count > 2 else { return 1..<1 }
        total += ellipsis
        var end = 1
        while end < widths.count - 1, total > available {
            total -= widths[end]
            end += 1
        }
        return 1..<end
    }
}
