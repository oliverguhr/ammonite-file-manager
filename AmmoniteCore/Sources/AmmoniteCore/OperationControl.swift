import Foundation
import Synchronization

public struct OperationProgress: Sendable {
    public internal(set) var totalBytes: Int64 = 0
    public internal(set) var completedBytes: Int64 = 0
    public internal(set) var totalItems = 0
    public internal(set) var completedItems = 0
    public internal(set) var currentName = ""
    var started: ContinuousClock.Instant?

    /// Whether the operation still waits for others.
    public var isWaiting: Bool { started == nil }

    /// `nil` while the amount of work is unknown.
    public var fraction: Double? {
        guard totalItems > 0 else { return nil }
        // Creating a small file takes about as long as writing this many bytes.
        func work(_ bytes: Int64, _ items: Int) -> Double { Double(bytes) + 100_000 * Double(items) }
        return min(work(completedBytes, completedItems) / work(totalBytes, totalItems), 1)
    }

    /// An estimate from the average speed so far, or `nil` while it would be a guess.
    public var remaining: Duration? { remaining(at: .now) }

    func remaining(at now: ContinuousClock.Instant) -> Duration? {
        guard let started, let fraction, fraction > 0.01, now - started > .seconds(1) else { return nil }
        return (now - started) * ((1 - fraction) / fraction)
    }
}

/// Connects a running operation with its observer: progress in one direction, cancel in the other.
public final class OperationControl: Sendable {
    private let state = Mutex((progress: OperationProgress(), isCancelled: false))

    public init() {}

    public var progress: OperationProgress { state.withLock { $0.progress } }
    public var isCancelled: Bool { state.withLock { $0.isCancelled } }
    public func cancel() { state.withLock { $0.isCancelled = true } }

    func update(_ change: (inout OperationProgress) -> Void) {
        state.withLock { change(&$0.progress) }
    }
}
