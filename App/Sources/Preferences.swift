import AmmoniteCore
import Foundation

/// Settings that apply to the whole app.
enum Preferences {
    /// UI tests and snapshots neither read nor change the settings of the user.
    static let defaults: UserDefaults = {
        guard LaunchOptions.current.isTesting else { return .standard }
        let name = "\(Bundle.main.bundleIdentifier!).testing"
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

    private static func set(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
