import Foundation

/// Collects the characters typed in a file view and finds the entry they lead to.
public struct TypeAhead: Sendable {
    /// After this pause, typing starts a new search.
    static let timeout: TimeInterval = 1

    private var text = ""
    private var lastInput: TimeInterval = -.infinity

    public init() {}

    /// Whether a space belongs to the text that is being typed.
    public func isActive(at time: TimeInterval) -> Bool {
        !text.isEmpty && time - lastInput <= Self.timeout
    }

    /// Returns the index of the first name that starts with everything typed so far.
    public mutating func type(_ characters: String, at time: TimeInterval, in names: [String]) -> Int? {
        text = isActive(at: time) ? text + characters : characters
        lastInput = time
        return names.firstIndex {
            $0.range(of: text, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}
