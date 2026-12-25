import Foundation

/// A mounted disk, disk image or network share.
public struct Volume: Equatable, Sendable {
    public let path: String
    public let name: String
    public let isEjectable: Bool

    private static let keys: Set<URLResourceKey> = [
        .volumeLocalizedNameKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey,
        .volumeIsRootFileSystemKey, .volumeURLKey,
    ]

    /// All volumes that Finder shows as well.
    public static func mounted() -> [Volume] {
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes
        )
        return (urls ?? []).compactMap { containing($0.path) }
    }

    /// The volume that a file or folder is on.
    public static func containing(_ path: String) -> Volume? {
        guard let root = try? URL(filePath: path).resourceValues(forKeys: [.volumeURLKey]).volume,
              let values = try? root.resourceValues(forKeys: keys) else { return nil }
        let isExternal = values.volumeIsInternal != true || values.volumeIsRemovable == true || values.volumeIsEjectable == true
        return Volume(
            path: root.path, name: values.volumeLocalizedName ?? root.lastPathComponent,
            isEjectable: isExternal && values.volumeIsRootFileSystem != true
        )
    }

    public func eject() async throws {
        try await FileManager.default.unmountVolume(
            at: URL(filePath: path), options: [.allPartitionsAndEjectDisk, .withoutUI]
        )
    }
}
