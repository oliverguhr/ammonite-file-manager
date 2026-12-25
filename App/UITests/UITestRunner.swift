#if DEBUG
import AppKit

/// Runs all UI tests one after the other inside the app, prints the results and quits with exit
/// code 0 when all of them pass.
enum UITestRunner {
    struct Test {
        let name: String
        let body: (UIDriver) async throws -> Void
    }

    static var tests: [Test] { scaffoldTests + browsingTests + pathBarTests }

    static func run(tree: String, output: String, filter: String) {
        Task {
            var failed = 0
            let selected = tests.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }
            let clock = ContinuousClock()
            for test in selected {
                let driver = UIDriver(test: test.name, tree: tree, output: output)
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
            }
            print("\(selected.count) UI tests, \(failed) failed")
            fflush(stdout)
            exit(failed == 0 && !selected.isEmpty ? 0 : 1)
        }
    }
}
#endif
