/// The folders visited in one window, for going back and forward.
public struct NavigationHistory: Equatable, Sendable {
    public private(set) var current: String
    private var backStack: [String] = []
    private var forwardStack: [String] = []

    public init(_ path: String) { current = path }

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }

    public mutating func visit(_ path: String) {
        guard path != current else { return }
        backStack.append(current)
        forwardStack = []
        current = path
    }

    public mutating func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(current)
        current = previous
    }

    public mutating func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(current)
        current = next
    }
}
