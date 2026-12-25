import Testing
@testable import AmmoniteCore

@Suite struct DropRulesTests {
    let folder = TemporaryFolder()

    private func action(_ names: [String], onto target: String, copy: Bool = true, move: Bool = true) -> DropRules.Action? {
        DropRules.action(for: names.map { folder.path + "/" + $0 }, onto: target, canCopy: copy, canMove: move)
    }

    @Test func followsFinder() {
        folder.file("a.txt")
        let target = folder.folder("target")
        #expect(action(["a.txt"], onto: target) == .move)
        #expect(action(["a.txt"], onto: target, move: false) == .copy)
        #expect(action(["a.txt"], onto: target, copy: false) == .move)
        #expect(action(["a.txt"], onto: "/dev") == .copy, "another volume")
        #expect(action(["a.txt"], onto: "/dev", copy: false) == .move)
        #expect(action(["a.txt"], onto: target, copy: false, move: false) == nil)
    }

    @Test func refusesDropsWithoutEffect() {
        folder.file("a.txt")
        folder.file("target/b.txt")
        let target = folder.path + "/target"
        #expect(action(["a.txt"], onto: folder.path) == nil, "it is already there")
        #expect(action(["a.txt"], onto: folder.path, move: false) == .copy, "this makes a second one")
        #expect(action(["a.txt", "target/b.txt"], onto: folder.path) == .move)
        #expect(action(["target"], onto: target) == nil)
        #expect(action(["target"], onto: target + "/inner") == nil)
        #expect(action([], onto: target) == nil)
    }
}
