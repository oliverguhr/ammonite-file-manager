import Foundation
import Testing
@testable import AmmoniteCore

@Suite struct DirectoryReaderTests {
    let folder = TemporaryFolder()

    @Test func readsAllKindsOfEntries() throws {
        folder.file("text.txt", "12345")
        folder.file(".hidden")
        folder.folder("Sub")
        folder.folder("Tool.app/Contents")
        symlink("Sub", folder.path + "/link")

        let entries = try DirectoryReader.read(folder.path)
        let byName = Dictionary(uniqueKeysWithValues: entries.map { ($0.name, $0) })
        #expect(Set(byName.keys) == ["text.txt", ".hidden", "Sub", "Tool.app", "link"])
        #expect(byName["text.txt"]?.size == 5)
        #expect(byName["text.txt"]?.path == folder.path + "/text.txt")
        #expect(byName["text.txt"]?.modified != nil)
        #expect(byName[".hidden"]?.isHidden == true)
        #expect(byName["Sub"]?.isFolder == true)
        #expect(byName["Sub"]?.size == nil)
        #expect(byName["Tool.app"]?.isPackage == true)
        #expect(byName["Tool.app"]?.isFolder == false)
        #expect(byName["link"]?.isSymbolicLink == true)
        #expect(byName["link"]?.isFolder == false)
        #expect(byName["text.txt"]?.kind.isEmpty == false)
        #expect(byName["Sub"]?.kind != byName["Tool.app"]?.kind)
    }

    @Test func readsThroughSymbolicLinks() throws {
        folder.file("Sub/a.txt")
        symlink("Sub", folder.path + "/link")
        #expect(try DirectoryReader.read(folder.path + "/link").map(\.path) == [folder.path + "/link/a.txt"])
    }

    @Test func reportsWhyAFolderCannotBeRead() {
        let file = folder.file("file")
        let locked = folder.folder("locked")
        chmod(locked, 0)
        defer { chmod(locked, 0o755) }
        #expect(throws: DirectoryError.notFound) { try DirectoryReader.read(folder.path + "/missing") }
        #expect(throws: DirectoryError.notAFolder) { try DirectoryReader.read(file) }
        #expect(throws: DirectoryError.noPermission) { try DirectoryReader.read(locked) }
    }
}
