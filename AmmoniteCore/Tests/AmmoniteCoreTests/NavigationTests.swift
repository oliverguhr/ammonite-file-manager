import Foundation
import Testing
@testable import AmmoniteCore

@Suite struct NavigationHistoryTests {
    @Test func goesBackAndForward() {
        var history = NavigationHistory("/a")
        #expect(!history.canGoBack && !history.canGoForward)
        history.visit("/b")
        history.visit("/c")
        history.goBack()
        #expect(history.current == "/b")
        #expect(history.canGoBack && history.canGoForward)
        history.goForward()
        #expect(history.current == "/c")
        #expect(!history.canGoForward)
    }

    @Test func visitingDropsTheForwardHistory() {
        var history = NavigationHistory("/a")
        history.visit("/b")
        history.goBack()
        history.visit("/c")
        #expect(!history.canGoForward)
        history.goBack()
        #expect(history.current == "/a")
    }

    @Test func ignoresTheCurrentFolderAndEmptyStacks() {
        var history = NavigationHistory("/a")
        history.visit("/a")
        history.goBack()
        history.goForward()
        #expect(history == NavigationHistory("/a"))
    }
}

@Suite struct PathInputTests {
    let folder = TemporaryFolder()

    private func folderFor(_ text: String) -> String? {
        PathInput.destination(for: text, relativeTo: folder.path)?.folder
    }

    @Test func acceptsAbsoluteRelativeAndHomePaths() {
        let sub = folder.folder("Sub")
        #expect(folderFor(sub) == sub)
        #expect(folderFor(sub + "/") == sub)
        #expect(folderFor("Sub") == sub)
        #expect(folderFor("Sub/../Sub/.") == sub)
        #expect(folderFor("~") == NSHomeDirectory())
        #expect(folderFor("/") == "/")
    }

    @Test func acceptsPastedPaths() {
        let sub = folder.folder("With Space")
        #expect(folderFor("  \(sub)\n") == sub)
        #expect(folderFor("\"\(sub)\"") == sub)
        #expect(folderFor("'\(sub)'") == sub)
        #expect(folderFor(sub.replacingOccurrences(of: " ", with: "\\ ")) == sub)
        #expect(folderFor(URL(filePath: sub).absoluteString) == sub)
    }

    @Test func selectsFilesAndPackagesInTheirFolder() {
        let file = folder.file("Sub/a.txt")
        let app = folder.folder("Tool.app")
        #expect(PathInput.destination(for: file, relativeTo: "/") == .init(folder: folder.path + "/Sub", selection: file))
        #expect(PathInput.destination(for: app, relativeTo: "/") == .init(folder: folder.path, selection: app))
        #expect(PathInput.destination(for: app + "/", relativeTo: "/") == .init(folder: app, selection: nil))
    }

    @Test func rejectsPathsThatDoNotExist() {
        #expect(folderFor("missing") == nil)
        #expect(folderFor("") == nil)
        #expect(folderFor("   ") == nil)
    }
}

@Suite struct PathCompleterTests {
    let folder = TemporaryFolder()

    @Test func completesAUniqueName() {
        folder.folder("Documents")
        folder.file("Data.txt")
        var completer = PathCompleter()
        #expect(completer.complete(folder.path + "/doc", relativeTo: "/") == folder.path + "/Documents/")
        #expect(completer.complete("Do", relativeTo: folder.path) == "Documents/")
        #expect(completer.complete("Dat", relativeTo: folder.path) == nil, "files are not offered")
        #expect(completer.complete("~", relativeTo: "/") == "~/")
    }

    @Test func completesTheCommonPrefixAndThenStepsThroughCandidates() {
        folder.folder("project-a")
        folder.folder("project-b")
        var completer = PathCompleter()
        #expect(completer.complete("pr", relativeTo: folder.path) == "project-")
        #expect(completer.complete("project-", relativeTo: folder.path) == "project-a")
        #expect(completer.complete("project-a", relativeTo: folder.path) == "project-b")
        #expect(completer.complete("project-b", relativeTo: folder.path) == "project-a")
        #expect(completer.complete("project-b", relativeTo: folder.path) == "project-b/", "edited text starts over")
    }

    @Test func offersHiddenFoldersOnlyAfterADot() {
        folder.folder(".config")
        var completer = PathCompleter()
        #expect(completer.complete("", relativeTo: folder.path) == nil)
        #expect(completer.complete(".c", relativeTo: folder.path) == ".config/")
    }
}
