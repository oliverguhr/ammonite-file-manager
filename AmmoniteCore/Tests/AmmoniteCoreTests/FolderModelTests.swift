import Foundation
import Testing
@testable import AmmoniteCore

@MainActor @Suite struct FolderModelTests {
    let folder = TemporaryFolder()

    private func loadedModel() async -> FolderModel {
        let model = FolderModel(path: folder.path, options: ListingOptions())
        await model.load()
        return model
    }

    private func names(_ model: FolderModel) -> [String] { model.visible.map(\.entry.name) }

    @Test func expandsAndCollapsesFoldersInPlace() async {
        folder.file("A/one.txt")
        folder.file("A/B/deep.txt")
        folder.file("z.txt")
        let model = await loadedModel()
        #expect(names(model) == ["A", "z.txt"])

        let a = model.roots[0]
        await model.expand(a)
        #expect(names(model) == ["A", "B", "one.txt", "z.txt"])
        #expect(a.isExpanded)
        await model.expand(a.children[0])
        #expect(names(model) == ["A", "B", "deep.txt", "one.txt", "z.txt"])

        await model.collapse(a)
        #expect(names(model) == ["A", "z.txt"])
        await model.expand(a)
        #expect(names(model) == ["A", "B", "one.txt", "z.txt"], "collapsing also collapses nested folders")
    }

    @Test func refreshKeepsNodesAndExpansion() async {
        folder.file("A/one.txt")
        folder.file("z.txt")
        let model = await loadedModel()
        let (a, z) = (model.roots[0], model.roots[1])
        await model.expand(a)

        folder.file("A/two.txt")
        folder.file("b.txt")
        await model.refresh(changed: [folder.path, folder.path + "/A"])
        #expect(names(model) == ["A", "one.txt", "two.txt", "b.txt", "z.txt"])
        #expect(model.node(folder.path + "/A") === a)
        #expect(model.node(folder.path + "/z.txt") === z)
    }

    @Test func refreshIgnoresFoldersThatAreNotShown() async {
        folder.folder("A/B")
        let model = await loadedModel()
        folder.file("new.txt")
        await model.refresh(changed: [folder.path + "/A/B"])
        #expect(names(model) == ["A"])
        await model.refresh(changed: nil)
        #expect(names(model) == ["A", "new.txt"])
    }

    @Test func optionsApplyWithoutReadingAgain() async {
        folder.file("a.txt")
        folder.file(".hidden")
        folder.file("Sub/inner.txt")
        let model = await loadedModel()
        await model.expand(model.roots[0])
        await model.setOptions(ListingOptions(showHidden: true))
        #expect(names(model) == ["Sub", "inner.txt", ".hidden", "a.txt"])
        await model.setOptions(ListingOptions(filter: "sub"))
        #expect(names(model) == ["Sub", "inner.txt"], "the filter does not apply inside expanded folders")
    }

    @Test func reportsErrorsAndRecovers() async throws {
        let path = folder.path + "/later"
        let model = FolderModel(path: path, options: ListingOptions())
        await model.load()
        #expect(model.error == .notFound)
        #expect(!model.isLoading)
        folder.file("later/a.txt")
        await model.refresh(changed: nil)
        #expect(model.error == nil)
        #expect(names(model) == ["a.txt"])
    }

    @Test func dropsExpandedFoldersThatVanish() async throws {
        folder.file("A/one.txt")
        let model = await loadedModel()
        await model.expand(model.roots[0])
        try FileManager.default.removeItem(atPath: folder.path + "/A")
        await model.refresh(changed: nil)
        #expect(names(model).isEmpty)
    }

    @Test func watcherReportsChangedFolders() async throws {
        folder.folder("A")
        var changed: Set<String> = []
        let watcher = FolderWatcher(path: folder.path) { changed.formUnion($0 ?? []) }
        // FSEvents needs a moment to start; the file is created repeatedly until it reports something.
        for attempt in 0..<50 where !changed.contains(folder.path + "/A") {
            folder.file("A/\(attempt)")
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(changed.contains(folder.path + "/A"))
        withExtendedLifetime(watcher) {}
    }
}
