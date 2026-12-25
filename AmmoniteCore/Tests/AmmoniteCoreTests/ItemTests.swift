import Foundation
import Testing
@testable import AmmoniteCore

@Suite struct FavoritesTests {
    @Test func insertsMovesAndRemoves() {
        var favorites = Favorites(["a", "b", "c"])
        favorites.insert(["x"], at: 1)
        #expect(favorites.paths == ["a", "x", "b", "c"])
        favorites.insert(["a"], at: 4)
        #expect(favorites.paths == ["x", "b", "c", "a"], "a folder is listed only once")
        favorites.insert(["a"], at: 0)
        #expect(favorites.paths == ["a", "x", "b", "c"])
        favorites.insert(["x"], at: 2)
        #expect(favorites.paths == ["a", "x", "b", "c"], "dropping it where it was changes nothing")
        favorites.insert(["y"], at: 99)
        favorites.remove("b")
        #expect(favorites.paths == ["a", "x", "c", "y"])
    }
}

@Suite struct ItemInfoTests {
    let folder = TemporaryFolder()

    @Test func readsDetails() throws {
        let file = folder.file("a.txt", "12345")
        chmod(file, 0o640)
        symlink("a.txt", folder.path + "/link")
        let info = try #require(ItemInfo(path: file))
        #expect(info.permissions == "rw-r-----")
        #expect(info.owner == NSUserName())
        #expect(info.created != nil)
        #expect(!info.isLocked)
        #expect(ItemInfo(path: folder.path + "/link")?.linkDestination == "a.txt")
        #expect(ItemInfo(path: folder.path + "/missing") == nil)
        #expect(ItemInfo.text(for: 0o755) == "rwxr-xr-x")
    }

    @Test func addsUpSizes() async {
        folder.file("a.txt", "12345")
        folder.file("folder/b.txt", "123")
        folder.file("folder/inner/c.txt", "1")
        let size = await ItemInfo.size(of: [folder.path + "/a.txt", folder.path + "/folder"])
        #expect(size?.bytes == 9)
        #expect(size?.items == 3)
        let path = folder.path
        let cancelled = Task { () -> Int64? in
            while !Task.isCancelled { await Task.yield() }
            return await ItemInfo.size(of: [path])?.bytes
        }
        cancelled.cancel()
        #expect(await cancelled.value == nil)
    }

    @Test func findsVolumes() {
        #expect(Volume.mounted().contains { $0.path == "/" && !$0.isEjectable })
        #expect(Volume.containing("/usr/bin")?.path == "/")
    }
}
