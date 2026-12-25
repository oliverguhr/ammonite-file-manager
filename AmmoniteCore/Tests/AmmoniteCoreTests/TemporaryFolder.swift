import Foundation

/// A fresh folder that is removed when the test ends.
final class TemporaryFolder {
    let path: String

    init() {
        let url = FileManager.default.temporaryDirectory.appending(path: "ammonite-tests-" + UUID().uuidString)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        path = url.path
    }

    deinit { try? FileManager.default.removeItem(atPath: path) }

    @discardableResult
    func file(_ name: String, _ content: String = "") -> String {
        let file = path + "/" + name
        folder((name as NSString).deletingLastPathComponent)
        FileManager.default.createFile(atPath: file, contents: Data(content.utf8))
        return file
    }

    @discardableResult
    func folder(_ name: String) -> String {
        let folder = name.isEmpty ? path : path + "/" + name
        try! FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        return folder
    }

    func exists(_ name: String) -> Bool {
        var info = stat()
        return lstat(path + "/" + name, &info) == 0
    }

    func content(_ name: String) -> String? {
        try? String(contentsOfFile: path + "/" + name, encoding: .utf8)
    }

    /// The names of all entries, including hidden ones.
    func names(_ folder: String = "") -> [String] {
        (try! FileManager.default.contentsOfDirectory(atPath: path + "/" + folder)).sorted()
    }
}
