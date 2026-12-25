import Foundation
import Testing
@testable import AmmoniteCore

/// A small temporary volume with its own Trash. HFS+ cannot clone, so every copy moves real data.
private final class TemporaryVolume {
    let folder = TemporaryFolder()
    var path: String { folder.path + "/volume" }

    init() throws {
        folder.folder("volume")
        try run("create", "-size", "30m", "-fs", "HFS+", "-volname", "AmmoniteTests", folder.path + "/image.dmg")
        try run("attach", "-nobrowse", "-owners", "on", "-mountpoint", path, folder.path + "/image.dmg")
    }

    deinit { try? run("detach", "-force", path) }

    private func run(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = [arguments[0], "-quiet"] + arguments.dropFirst()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    }

    /// Staging folders of unfinished copies.
    var leftovers: [String] {
        let files = FileManager.default.enumerator(atPath: path)?.compactMap { $0 as? String } ?? []
        return files.filter { $0.hasSuffix(".bin") }
    }
}

/// Everything that behaves differently between two volumes.
@Suite struct VolumeTests {
    @Test func transfersBetweenVolumes() throws {
        let volume = try TemporaryVolume()
        let source = TemporaryFolder()
        func run(_ operation: FileOperation, _ control: OperationControl = OperationControl()) -> OperationResult {
            FileOperationRunner(control: control, resolve: { _ in ConflictDecision(.cancel) }).run(operation)
        }

        // Moving copies first and then moves the original to the Trash; undo brings it back.
        volume.folder.file("volume/folder/inner.txt", "inner")
        var result = run(.move([volume.path + "/folder"], to: source.path))
        #expect(result.failures.isEmpty)
        #expect(source.content("folder/inner.txt") == "inner")
        #expect(!volume.folder.exists("volume/folder"))
        guard case .trashed(_, let trashed)? = result.changes.last else {
            Issue.record("the original is not in the Trash: \(result.changes)")
            return
        }
        #expect(trashed.contains("/volume/.Trashes/"))
        // The copy would go to the Trash of the user, so only the original is restored here.
        result = run(.revert([result.changes.last!]))
        #expect(result.failures.isEmpty)
        #expect(volume.folder.content("volume/folder/inner.txt") == "inner")

        // A symbolic link belongs to the volume that it is on, not to the one that it points to.
        symlink(source.path, volume.path + "/link")
        #expect(run(.move([volume.path + "/link"], to: source.path)).failures.isEmpty)
        #expect(source.names() == ["folder", "link"])

        // A copy that does not fit leaves nothing behind.
        FileManager.default.createFile(atPath: source.path + "/large.bin", contents: Data(count: 50_000_000))
        result = run(.copy([source.path + "/large.bin"], to: volume.path))
        #expect(result.failures.map(\.error) == [.diskFull])
        #expect(volume.leftovers.isEmpty)

        // Neither does one that is cancelled halfway.
        source.folder("many")
        for index in 0..<20 {
            FileManager.default.createFile(atPath: source.path + "/many/\(index).bin", contents: Data(count: 1_000_000))
        }
        let control = OperationControl()
        let observer = Thread {
            while control.progress.completedBytes < 3_000_000 { usleep(50) }
            control.cancel()
        }
        observer.start()
        result = run(.move([source.path + "/many"], to: volume.path), control)
        #expect(result.wasCancelled)
        #expect(result.changes.isEmpty)
        #expect(control.progress.totalBytes == 20_000_000)
        #expect(control.progress.completedBytes < 20_000_000)
        #expect(volume.leftovers.isEmpty)
        #expect(source.names("many").count == 20, "the originals stay")

        #expect(run(.copy([source.path + "/many"], to: volume.path)).failures.isEmpty)
        #expect(volume.leftovers.count == 20)
    }
}
