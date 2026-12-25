#if DEBUG
import AppKit
import Synchronization

/// Runs all UI tests one after the other inside the app, prints the results and quits with exit
/// code 0 when all of them pass.
enum UITestRunner {
    struct Test {
        let name: String
        var timeout = 40
        let body: (UIDriver) async throws -> Void
    }

    static var tests: [Test] {
        scaffoldTests + browsingTests + pathBarTests + viewTests + selectionTests + operationTests
            + integrationTests + polishTests
    }

    /// Runs only when it is asked for by name, because it writes 10 GB to the disk.
    static var expensiveTests: [Test] { [largeCopyTest] }

    /// Quits when the main thread is blocked, which no test could report itself.
    nonisolated private static let watchdog = Mutex<(test: String, deadline: ContinuousClock.Instant)?>(nil)

    private static func startWatchdog() {
        Thread.detachNewThread {
            while true {
                Thread.sleep(forTimeInterval: 0.5)
                guard let (test, deadline) = watchdog.withLock({ $0 }), ContinuousClock.now > deadline else { continue }
                print("✘ \(test) FAILED: the app does not respond")
                fflush(stdout)
                exit(1)
            }
        }
    }

    /// The tests change files next to the tree, so they refuse to run anywhere but on the temporary
    /// disk image that scripts/fixtures.sh creates.
    private static func isFixture(_ tree: String) -> Bool {
        let volume = URL(filePath: tree).deletingLastPathComponent()
        let isVolume = (try? volume.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true
        return isVolume && volume.deletingLastPathComponent().lastPathComponent.hasPrefix("ammonite-fixture.")
    }

    static func run(tree: String, output: String, filter: String) {
        guard isFixture(tree) else {
            print("✘ Not a fixture tree: \(tree)")
            exit(1)
        }
        startWatchdog()
        Task {
            var failed = 0
            let part = LaunchOptions.current.uiTestPart
            let isSnapshot = LaunchOptions.current.snapshotOutput != nil
            let selected = (isSnapshot ? snapshots : filter.isEmpty ? tests : tests + expensiveTests)
                .filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }
                .enumerated().filter { $0.offset % part.count == part.index }.map(\.element)
            let clock = ContinuousClock()
            for test in selected {
                let driver = UIDriver(test: test.name, tree: tree, output: output)
                watchdog.withLock { $0 = (test.name, .now + .seconds(test.timeout)) }
                var result = "passed"
                let duration = await clock.measure {
                    do {
                        try await driver.reset()
                        try await test.body(driver)
                    } catch {
                        result = "FAILED: \(error)"
                        failed += 1
                        await driver.screenshot("failure")
                    }
                }
                print("\(result == "passed" ? "✔" : "✘") \(test.name) \(result) (\(duration.formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1)))))")
                fflush(stdout)
            }
            print("\(selected.count) UI tests, \(failed) failed")
            fflush(stdout)
            exit(failed == 0 && !selected.isEmpty ? 0 : 1)
        }
    }
}
#endif
