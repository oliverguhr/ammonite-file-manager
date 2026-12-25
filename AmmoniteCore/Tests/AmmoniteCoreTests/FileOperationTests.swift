import Foundation
import Testing
@testable import AmmoniteCore

/// Runs operations in a temporary folder with a replacement for the Trash of the user.
final class OperationSandbox {
    let folder = TemporaryFolder()
    let trashFolder = TemporaryFolder()
    var decisions: [ConflictDecision] = []
    private(set) var conflicts: [Conflict] = []

    @discardableResult
    func run(_ operation: FileOperation, control: OperationControl = OperationControl()) -> OperationResult {
        FileOperationRunner(
            control: control,
            resolve: { conflict in
                self.conflicts.append(conflict)
                return self.decisions.isEmpty ? ConflictDecision(.cancel) : self.decisions.removeFirst()
            },
            trash: { path in
                let target = self.trashFolder.path + "/" + UUID().uuidString
                try FileManager.default.moveItem(atPath: path, toPath: target)
                return target
            }
        ).run(operation)
    }

    func path(_ name: String) -> String { folder.path + "/" + name }
}

@Suite struct FileOperationTests {
    let box = OperationSandbox()
    var folder: TemporaryFolder { box.folder }

    // MARK: Copy and move

    @Test func copiesFilesFoldersAndLinks() throws {
        folder.file("source/a.txt", "A")
        folder.file("source/sub/b.txt", "B")
        symlink("a.txt", box.path("source/link"))
        chmod(box.path("source/a.txt"), 0o755)
        setxattr(box.path("source/a.txt"), "test", "value", 5, 0, 0)
        folder.folder("target")

        let result = box.run(.copy([box.path("source")], to: box.path("target")))
        #expect(result.failures.isEmpty)
        #expect(result.changes == [.created(box.path("target/source"))])
        #expect(folder.content("target/source/sub/b.txt") == "B")
        #expect(folder.content("source/a.txt") == "A", "the original stays")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: box.path("target/source/link")) == "a.txt")
        #expect(FileManager.default.isExecutableFile(atPath: box.path("target/source/a.txt")))
        #expect(getxattr(box.path("target/source/a.txt"), "test", nil, 0, 0, 0) == 5)
        #expect(folder.names("target") == ["source"], "no staging folder is left behind")
    }

    @Test func movesItems() {
        folder.file("a.txt", "A")
        folder.folder("target")
        let result = box.run(.move([box.path("a.txt")], to: box.path("target")))
        #expect(result.changes == [.moved(from: box.path("a.txt"), to: box.path("target/a.txt"))])
        #expect(!folder.exists("a.txt"))
        #expect(folder.content("target/a.txt") == "A")
    }

    @Test func copyingIntoTheSameFolderMakesASecondItem() {
        folder.file("a.txt", "A")
        box.run(.copy([box.path("a.txt")], to: folder.path))
        #expect(folder.names() == ["a 2.txt", "a.txt"])
        box.run(.move([box.path("a.txt")], to: folder.path))
        #expect(folder.names() == ["a 2.txt", "a.txt"], "moving into the same folder changes nothing")
    }

    @Test func refusesToPutAFolderIntoItself() {
        folder.folder("a/b")
        symlink("a", box.path("link"))
        for operation in [
            FileOperation.move([box.path("a")], to: box.path("a")), .move([box.path("a")], to: box.path("a/b")),
            .copy([box.path("a")], to: box.path("a/b")), .copy([box.path("a")], to: box.path("link/b")),
        ] {
            let result = box.run(operation)
            #expect(result.failures.map(\.error) == [.intoItself])
        }
        #expect(folder.exists("a/b"))
        #expect(folder.names("a/b").isEmpty)
    }

    @Test func continuesAfterErrors() {
        folder.file("a.txt")
        folder.file("c.txt")
        folder.folder("target")
        let result = box.run(.copy([box.path("a.txt"), box.path("missing"), box.path("c.txt")], to: box.path("target")))
        #expect(result.failures == [OperationFailure(path: box.path("missing"), error: .notFound)])
        #expect(folder.names("target") == ["a.txt", "c.txt"])
    }

    @Test func reportsUnreadableFilesInsideAFolderAndCopiesTheRest() {
        folder.file("source/a.txt", "A")
        folder.file("source/locked.txt", "secret")
        folder.folder("target")
        chmod(box.path("source/locked.txt"), 0)
        let result = box.run(.copy([box.path("source")], to: box.path("target")))
        #expect(result.failures.map(\.path) == [box.path("source/locked.txt")])
        #expect(result.failures.first?.error == .noPermission)
        #expect(folder.content("target/source/a.txt") == "A")
    }

    /// Read-only folders, locked files and the access control list that the Documents folder has.
    @Test func copiesProtectedItemsWithTheirAttributes() throws {
        folder.file("source/inner/a.txt", "A")
        folder.file("locked.txt", "L")
        folder.file("documents/d.txt", "D")
        folder.folder("target")
        let access = try Process.run(
            URL(filePath: "/bin/chmod"), arguments: ["+a", "group:everyone deny delete", box.path("documents")]
        )
        access.waitUntilExit()
        let date = Date(timeIntervalSince1970: 1_000_000_000)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: box.path("source/inner"))
        for name in ["source/inner", "source"] { chmod(box.path(name), 0o555) }
        chflags(box.path("locked.txt"), UInt32(UF_IMMUTABLE))
        defer {
            for name in ["source", "source/inner", "target/source", "target/source/inner"] { chmod(box.path(name), 0o755) }
            for name in ["locked.txt", "target/locked.txt"] { chflags(box.path(name), 0) }
            for name in ["documents", "target/documents"] {
                let empty = acl_init(0)
                acl_set_file(box.path(name), ACL_TYPE_EXTENDED, empty)
                acl_free(UnsafeMutableRawPointer(empty))
            }
        }

        let names = ["source", "locked.txt", "documents"]
        #expect(box.run(.copy(names.map(box.path), to: box.path("target"))).failures.isEmpty)
        #expect(folder.content("target/source/inner/a.txt") == "A")
        #expect(folder.content("target/documents/d.txt") == "D")
        for name in ["source", "source/inner"] {
            let attributes = try FileManager.default.attributesOfItem(atPath: box.path("target/" + name))
            #expect(attributes[.posixPermissions] as? Int == 0o555)
        }
        let copied = try FileManager.default.attributesOfItem(atPath: box.path("target/source/inner"))
        #expect(copied[.modificationDate] as? Date == date)
        #expect(acl_get_file(box.path("target/documents"), ACL_TYPE_EXTENDED) != nil)

        for operation in [
            FileOperation.rename(box.path("target/locked.txt"), to: "x.txt"), .trash([box.path("target/locked.txt")]),
            .move([box.path("target/locked.txt")], to: folder.path + "/documents"),
        ] {
            #expect(box.run(operation).failures.map(\.error) == [.locked])
        }
    }

    @Test func reportsATargetWithoutWritePermission() {
        folder.file("a.txt")
        folder.folder("target")
        chmod(box.path("target"), 0o555)
        defer { chmod(box.path("target"), 0o755) }
        #expect(box.run(.copy([box.path("a.txt")], to: box.path("target"))).failures.map(\.error) == [.noPermission])
        #expect(box.run(.move([box.path("a.txt")], to: box.path("target"))).failures.map(\.error) == [.noPermission])
        #expect(folder.exists("a.txt"))
    }

    // MARK: Conflicts

    @Test func replacingMovesTheOldItemToTheTrash() {
        folder.file("a.txt", "new")
        folder.file("target/a.txt", "old")
        box.decisions = [ConflictDecision(.replace)]
        let result = box.run(.copy([box.path("a.txt")], to: box.path("target")))
        #expect(folder.content("target/a.txt") == "new")
        #expect(box.trashFolder.names().count == 1)
        #expect(result.changes.count == 2)

        box.run(.revert(result.changes))
        #expect(folder.content("target/a.txt") == "old", "undo brings the replaced item back")
    }

    @Test func skippingAndKeepingBoth() {
        for name in ["a.txt", "b.txt"] {
            folder.file(name, "new")
            folder.file("target/" + name, "old")
        }
        box.decisions = [ConflictDecision(.skip), ConflictDecision(.keepBoth)]
        box.run(.move([box.path("a.txt"), box.path("b.txt")], to: box.path("target")))
        #expect(folder.names("target") == ["a.txt", "b 2.txt", "b.txt"])
        #expect(folder.content("target/a.txt") == "old")
        #expect(folder.content("target/b.txt") == "old")
        #expect(folder.content("target/b 2.txt") == "new")
        #expect(folder.exists("a.txt"), "a skipped item stays where it was")
        #expect(box.conflicts.map(\.hasMore) == [true, false])
    }

    @Test func appliesADecisionToAllFurtherConflicts() {
        let names = ["a", "b", "c"]
        for name in names {
            folder.file(name, "new")
            folder.file("target/" + name, "old")
        }
        box.decisions = [ConflictDecision(.replace, appliesToAll: true)]
        box.run(.copy(names.map(box.path), to: box.path("target")))
        #expect(box.conflicts.count == 1)
        #expect(names.allSatisfy { folder.content("target/" + $0) == "new" })
    }

    @Test func cancellingInTheDialogStopsTheOperation() {
        folder.file("a", "new")
        folder.file("b", "new")
        folder.file("target/a", "old")
        box.decisions = [ConflictDecision(.cancel)]
        let result = box.run(.copy([box.path("a"), box.path("b")], to: box.path("target")))
        #expect(result.wasCancelled)
        #expect(folder.names("target") == ["a"])
        #expect(folder.content("target/a") == "old")
    }

    @Test func refusesToReplaceAFolderThatContainsTheSource() {
        folder.file("a/a/inner.txt", "keep")
        box.decisions = [ConflictDecision(.replace)]
        let result = box.run(.move([box.path("a/a")], to: folder.path))
        #expect(result.failures.map(\.error) == [.intoItself])
        #expect(folder.content("a/a/inner.txt") == "keep")
    }

    // MARK: Other operations

    @Test func duplicatesWithTheNamesOfFinder() {
        folder.file("a.txt")
        folder.folder("my.folder")
        box.run(.duplicate([box.path("a.txt"), box.path("my.folder")], suffix: "copy"))
        box.run(.duplicate([box.path("a copy.txt")], suffix: "copy"))
        #expect(folder.names() == ["a copy 2.txt", "a copy.txt", "a.txt", "my.folder", "my.folder copy"])
    }

    @Test func renames() {
        folder.file("a.txt", "A")
        folder.file("b.txt", "B")
        #expect(box.run(.rename(box.path("a.txt"), to: "c.txt")).failures.isEmpty)
        #expect(folder.names() == ["b.txt", "c.txt"])
        #expect(box.run(.rename(box.path("c.txt"), to: "b.txt")).failures.map(\.error) == [.alreadyExists])
        #expect(folder.content("b.txt") == "B", "an existing file is never overwritten")
        #expect(box.run(.rename(box.path("c.txt"), to: "C.txt")).failures.isEmpty)
        #expect(folder.names() == ["C.txt", "b.txt"], "changing only the case works")
        for name in ["", ".", "..", "x/y", String(repeating: "x", count: 256)] {
            #expect(box.run(.rename(box.path("b.txt"), to: name)).failures.map(\.error) == [.invalidName])
        }
    }

    @Test func createsFoldersWithFreeNames() {
        #expect(box.run(.newFolder(in: folder.path, name: "untitled folder")).resultingPaths == [box.path("untitled folder")])
        box.run(.newFolder(in: folder.path, name: "untitled folder"))
        #expect(folder.names() == ["untitled folder", "untitled folder 2"])
    }

    @Test func makesAliases() throws {
        let file = folder.file("a.txt", "A")
        box.run(.makeAlias([file], suffix: "alias"))
        let alias = URL(filePath: box.path("a alias.txt"))
        #expect(DirectoryReader.entry(alias.path)?.isAlias == true)
        #expect(DirectoryReader.entry(alias.path)?.kind != DirectoryReader.entry(file)?.kind)
        #expect(try URL(resolvingAliasFileAt: alias).lastPathComponent == "a.txt")
    }

    @Test func compresses() throws {
        folder.file("a.txt", "A")
        folder.file("sub/b.txt", "B")
        let result = box.run(.compress([box.path("a.txt"), box.path("sub")], archiveName: "Archive.zip"))
        #expect(result.changes == [.created(box.path("Archive.zip"))])
        #expect(folder.names() == ["Archive.zip", "a.txt", "sub"])
        let unzip = try Process.run(
            URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", box.path("Archive.zip"), box.path("out")]
        )
        unzip.waitUntilExit()
        #expect(folder.content("out/a.txt") == "A")
        #expect(folder.content("out/sub/b.txt") == "B")
    }

    // MARK: Undo and redo

    @Test func undoesAndRedoesEveryChange() {
        folder.file("a.txt", "A")
        folder.file("b.txt", "B")
        folder.folder("target")
        let operations: [(FileOperation, [String], [String])] = [
            (.copy([box.path("a.txt")], to: box.path("target")), ["a.txt", "b.txt", "target"], ["a.txt"]),
            (.move([box.path("a.txt"), box.path("b.txt")], to: box.path("target")), ["target"], ["a.txt", "b.txt"]),
            (.trash([box.path("a.txt")]), ["b.txt", "target"], []),
            (.rename(box.path("a.txt"), to: "A.txt"), ["A.txt", "b.txt", "target"], []),
            (.newFolder(in: folder.path, name: "new"), ["a.txt", "b.txt", "new", "target"], []),
        ]
        for (operation, root, target) in operations {
            var result = box.run(operation)
            for _ in 0..<2 {
                #expect(folder.names() == root)
                #expect(folder.names("target") == target)
                result = box.run(.revert(result.changes))
                #expect(result.failures.isEmpty)
                #expect(folder.names() == ["a.txt", "b.txt", "target"])
                #expect(folder.names("target").isEmpty)
                result = box.run(.revert(result.changes))
                #expect(result.failures.isEmpty)
            }
            box.run(.revert(result.changes))
        }
        #expect(folder.content("a.txt") == "A")
    }

    @Test func undoNeverOverwrites() {
        folder.file("a.txt", "old")
        let result = box.run(.rename(box.path("a.txt"), to: "b.txt"))
        folder.file("a.txt", "new")
        #expect(box.run(.revert(result.changes)).failures.map(\.error) == [.alreadyExists])
        #expect(folder.content("a.txt") == "new")
        #expect(folder.content("b.txt") == "old")
    }
}

@Suite struct OperationProgressTests {
    @Test func estimatesTheRemainingTime() {
        var progress = OperationProgress()
        let start = ContinuousClock.now
        #expect(progress.fraction == nil)
        progress.started = start
        progress.totalBytes = 300_000
        progress.totalItems = 1
        progress.completedBytes = 100_000
        #expect(progress.fraction == 0.25, "a file counts like 100 kB in addition to its size")
        #expect(progress.remaining(at: start + .milliseconds(500)) == nil, "too early for an estimate")
        #expect(progress.remaining(at: start + .seconds(10)) == .seconds(30))
    }

    @Test func aCancelledOperationDoesNotStart() {
        let box = OperationSandbox()
        box.folder.file("a.txt")
        let control = OperationControl()
        control.cancel()
        let result = box.run(.trash([box.path("a.txt")]), control: control)
        #expect(result.wasCancelled)
        #expect(result.changes.isEmpty)
        #expect(box.folder.exists("a.txt"))
    }
}
