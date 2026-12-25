import Testing
@testable import AmmoniteCore

@Suite struct PathSegmentTests {
    @Test func splitsAnAbsolutePath() {
        #expect(PathSegment.segments(of: "/a/b c") == [
            PathSegment(name: "/", path: "/"),
            PathSegment(name: "a", path: "/a"),
            PathSegment(name: "b c", path: "/a/b c"),
        ])
        #expect(PathSegment.segments(of: "/").map(\.path) == ["/"])
    }

    @Test func hidesNothingWhenEverythingFits() {
        #expect(PathSegment.hiddenRange(widths: [10, 10, 10], ellipsis: 5, available: 30).isEmpty)
    }

    @Test func hidesMiddleSegmentsFromTheLeft() {
        #expect(PathSegment.hiddenRange(widths: [10, 20, 20, 20], ellipsis: 5, available: 60) == 1..<2)
        #expect(PathSegment.hiddenRange(widths: [10, 20, 20, 20], ellipsis: 5, available: 40) == 1..<3)
    }

    @Test func neverHidesTheFirstAndTheLastSegment() {
        #expect(PathSegment.hiddenRange(widths: [10, 20, 90], ellipsis: 5, available: 40) == 1..<2)
        #expect(PathSegment.hiddenRange(widths: [10, 90], ellipsis: 5, available: 40).isEmpty)
    }
}
