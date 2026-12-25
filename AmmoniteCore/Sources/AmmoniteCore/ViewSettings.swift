import Foundation

public enum ViewMode: String, Codable, Sendable {
    case list, icons
}

/// How one folder is presented.
public struct ViewSettings: Codable, Equatable, Sendable {
    public var mode: ViewMode
    public var sortKey: SortKey
    public var ascending: Bool
    public var iconSize: Double

    public static let iconSizes = 32.0...256.0

    public init(mode: ViewMode = .list, sortKey: SortKey = .name, ascending: Bool = true, iconSize: Double = 64) {
        self.mode = mode
        self.sortKey = sortKey
        self.ascending = ascending
        self.iconSize = iconSize
    }
}

/// Remembers the view settings of every folder that differs from the default.
@MainActor
public final class ViewSettingsStore {
    private let defaults: UserDefaults
    private static let defaultKey = "defaultViewSettings"
    private static let foldersKey = "folderViewSettings"
    // shortcut: all folders are written together on every change, which is fine for thousands of
    // folders; move to one file per folder if this ever shows up in a profile.
    private var folders: [String: ViewSettings]

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        folders = Self.decode(defaults.data(forKey: Self.foldersKey)) ?? [:]
        standard = Self.decode(defaults.data(forKey: Self.defaultKey)) ?? ViewSettings()
    }

    /// The settings of all folders that have none of their own.
    public var standard: ViewSettings {
        didSet { defaults.set(try? JSONEncoder().encode(standard), forKey: Self.defaultKey) }
    }

    public subscript(path: String) -> ViewSettings {
        get { folders[path] ?? standard }
        set {
            folders[path] = newValue == standard ? nil : newValue
            defaults.set(try? JSONEncoder().encode(folders), forKey: Self.foldersKey)
        }
    }

    private static func decode<Value: Decodable>(_ data: Data?) -> Value? {
        data.flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}
