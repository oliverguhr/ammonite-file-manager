import Foundation

/// Runs file operations in the background.
///
/// Transfers run one after the other. Quick operations such as renaming have a queue of their own, so
/// that they do not wait for a long copy.
public final class FileOperationQueue: Sendable {
    private let transfers = DispatchQueue(label: "ammonite.transfers", qos: .userInitiated)
    private let quick = DispatchQueue(label: "ammonite.quick", qos: .userInitiated)

    public init() {}

    /// `resolve` is called on a background thread and may block it until there is a decision.
    public func run(
        _ operation: FileOperation, control: OperationControl = OperationControl(),
        resolve: @escaping @Sendable (Conflict) -> ConflictDecision
    ) async -> OperationResult {
        await withCheckedContinuation { continuation in
            (operation.isTransfer ? transfers : quick).async {
                continuation.resume(returning: FileOperationRunner(control: control, resolve: resolve).run(operation))
            }
        }
    }
}
