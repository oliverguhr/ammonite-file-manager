import Foundation
import Testing
@testable import AmmoniteCore

@Suite struct ListingOptionsTests {
    private let entries = [
        FileEntry(path: "/f/file 10.txt", size: 1, modified: Date(timeIntervalSince1970: 3)),
        FileEntry(path: "/f/File 2.txt", size: 30, modified: Date(timeIntervalSince1970: 1)),
        FileEntry(path: "/f/zeta", isDirectory: true, modified: Date(timeIntervalSince1970: 2)),
        FileEntry(path: "/f/Beta", isDirectory: true, modified: Date(timeIntervalSince1970: 4)),
        FileEntry(path: "/f/.secret", isHidden: true, size: 5),
        FileEntry(path: "/f/App.app", isDirectory: true, isPackage: true),
    ]

    private func names(_ options: ListingOptions) -> [String] {
        options.arrange(entries.shuffled()).map(\.name)
    }

    @Test func sortsNamesLikeFinderWithFoldersFirst() {
        #expect(names(ListingOptions()) == ["Beta", "zeta", "App.app", "File 2.txt", "file 10.txt"])
    }

    @Test func foldersStayOnTopWhenDescending() {
        #expect(names(ListingOptions(ascending: false)) == ["zeta", "Beta", "file 10.txt", "File 2.txt", "App.app"])
    }

    @Test func mixesFoldersAndFilesOnRequest() {
        #expect(names(ListingOptions(foldersFirst: false)) == ["App.app", "Beta", "File 2.txt", "file 10.txt", "zeta"])
    }

    @Test func sortsByDateAndSize() {
        #expect(names(ListingOptions(sortKey: .modified)) == ["zeta", "Beta", "App.app", "File 2.txt", "file 10.txt"])
        #expect(names(ListingOptions(sortKey: .size, ascending: false))
            == ["zeta", "Beta", "File 2.txt", "file 10.txt", "App.app"])
    }

    @Test func showsHiddenEntriesOnRequest() {
        #expect(names(ListingOptions(showHidden: true)).contains(".secret"))
        #expect(!names(ListingOptions()).contains(".secret"))
    }

    @Test func filtersIgnoringCaseAndDiacritics() {
        #expect(names(ListingOptions(filter: "FILE")) == ["File 2.txt", "file 10.txt"])
        #expect(names(ListingOptions(filter: "bèta")) == ["Beta"])
        #expect(names(ListingOptions(filter: "nothing")).isEmpty)
    }
}
