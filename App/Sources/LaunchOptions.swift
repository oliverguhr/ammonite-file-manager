import Foundation

/// Options passed on the command line.
struct LaunchOptions {
    /// `--open <folder>`: opens one window on this folder and skips state restoration.
    private(set) var folder: String?
    /// `--ui-test <output folder>`: runs the UI tests on the opened folder and quits (debug builds).
    private(set) var uiTestOutput: String?
    /// `--snapshot <output folder>`: draws predefined window states instead of running the tests.
    private(set) var snapshotOutput: String?
    /// `--ui-test-filter <text>`: runs only the tests whose name contains the text.
    private(set) var uiTestFilter = ""
    /// `--ui-test-part <index>/<count>`: runs only every count-th test, so that several instances of the
    /// app can share the work.
    private(set) var uiTestPart = (index: 0, count: 1)

    var isTesting: Bool { uiTestOutput != nil || snapshotOutput != nil }

    static let current = LaunchOptions(arguments: CommandLine.arguments)

    init(arguments: [String]) {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        func path(after flag: String) -> String? {
            value(after: flag).map { URL(filePath: $0).path }
        }
        folder = path(after: "--open")
        uiTestOutput = path(after: "--ui-test")
        snapshotOutput = path(after: "--snapshot")
        uiTestFilter = value(after: "--ui-test-filter") ?? ""
        let part = (value(after: "--ui-test-part") ?? "").split(separator: "/").compactMap { Int($0) }
        if part.count == 2, part[1] > 0 { uiTestPart = (part[0], part[1]) }
    }
}
