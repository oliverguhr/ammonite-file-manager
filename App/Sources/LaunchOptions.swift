import Foundation

/// Options passed on the command line.
struct LaunchOptions {
    /// `--open <folder>`: opens one window on this folder and skips state restoration.
    private(set) var folder: String?
    /// `--ui-test <output folder>`: runs the UI tests on the opened folder and quits (debug builds).
    private(set) var uiTestOutput: String?
    /// `--ui-test-filter <text>`: runs only the tests whose name contains the text.
    private(set) var uiTestFilter = ""

    var isTesting: Bool { uiTestOutput != nil }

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
        uiTestFilter = value(after: "--ui-test-filter") ?? ""
    }
}
