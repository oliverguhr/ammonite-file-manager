import Testing
@testable import AmmoniteCore

@Suite struct TypeAheadTests {
    private let names = ["Alpha", "Éclair", "file 1", "file 10", "Final"]

    @Test func collectsCharactersTypedQuickly() {
        var typeAhead = TypeAhead()
        #expect(typeAhead.type("f", at: 0, in: names) == 2)
        #expect(typeAhead.type("i", at: 0.3, in: names) == 2)
        #expect(typeAhead.type("n", at: 0.6, in: names) == 4)
    }

    @Test func startsOverAfterAPause() {
        var typeAhead = TypeAhead()
        #expect(typeAhead.type("f", at: 0, in: names) == 2)
        #expect(typeAhead.isActive(at: 0.9))
        #expect(!typeAhead.isActive(at: 1.5))
        #expect(typeAhead.type("a", at: 1.5, in: names) == 0)
    }

    @Test func ignoresCaseAndDiacritics() {
        var typeAhead = TypeAhead()
        #expect(typeAhead.type("ec", at: 0, in: names) == 1)
        #expect(typeAhead.type("x", at: 5, in: names) == nil)
    }
}
