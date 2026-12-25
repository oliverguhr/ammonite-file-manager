import AmmoniteCore
import Foundation

/// Settings that apply to the whole app.
enum Preferences {
    /// UI tests and snapshots neither read nor change the settings of the user.
    static let defaults: UserDefaults = {
        guard LaunchOptions.current.isTesting else { return .standard }
        // Instances that run at the same time must not share their settings.
        let name = "\(Bundle.main.bundleIdentifier!).testing-\(LaunchOptions.current.uiTestPart.index)"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)!
    }()

    static let viewSettings = ViewSettingsStore(defaults: defaults)

    static let didChange = Notification.Name("PreferencesDidChange")

    static var foldersFirst: Bool {
        get { defaults.object(forKey: "foldersFirst") as? Bool ?? true }
        set { set(newValue, "foldersFirst") }
    }

    static var showHidden: Bool {
        get { defaults.bool(forKey: "showHidden") }
        set { set(newValue, "showHidden") }
    }

    /// Whether Return renames, as in Finder, or opens the selection. F2 always renames.
    static var returnRenames: Bool {
        get { defaults.object(forKey: "returnRenames") as? Bool ?? true }
        set { set(newValue, "returnRenames") }
    }

    static var favorites: Favorites {
        get { Favorites(defaults.stringArray(forKey: "favorites") ?? []) }
        set { set(newValue.paths, "favorites") }
    }

    /// How folders are shown that have no settings of their own.
    static var standardView: ViewSettings {
        get { viewSettings.standard }
        set {
            viewSettings.standard = newValue
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }

    private static func set(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
