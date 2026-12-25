import Foundation
import Testing
@testable import AmmoniteCore

@MainActor @Suite struct ViewSettingsTests {
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let name = "ammonite-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        body(defaults)
        defaults.removePersistentDomain(forName: name)
    }

    @Test func remembersSettingsPerFolder() {
        withDefaults { defaults in
            let store = ViewSettingsStore(defaults: defaults)
            store["/a"] = ViewSettings(mode: .icons, sortKey: .size, ascending: false)
            #expect(store["/b"] == ViewSettings())

            let reopened = ViewSettingsStore(defaults: defaults)
            #expect(reopened["/a"] == ViewSettings(mode: .icons, sortKey: .size, ascending: false))
        }
    }

    @Test func foldersWithoutSettingsFollowTheDefault() {
        withDefaults { defaults in
            let store = ViewSettingsStore(defaults: defaults)
            store["/a"] = ViewSettings(sortKey: .kind)
            store["/b"] = ViewSettings()
            store.standard = ViewSettings(mode: .icons)
            #expect(store["/a"].mode == .list)
            #expect(store["/b"].mode == .icons)
            #expect(ViewSettingsStore(defaults: defaults).standard.mode == .icons)
        }
    }
}
