#if DEBUG
import AppKit

extension UITestRunner {
    static var scaffoldTests: [Test] {
        [
            Test(name: "Window shows sidebar and path bar") { ui in
                let bar = try await ui.element("pathbar")
                try ui.expect(bar.visibleRect.height > 0, "the path bar is visible")
                _ = try await ui.element("sidebar")
                _ = try await ui.element("pathbar.segment." + ui.tree)
                await ui.screenshot("light")
                NSApp.appearance = NSAppearance(named: .darkAqua)
                await ui.screenshot("dark")
            },
            Test(name: "Clicking a path segment navigates") { ui in
                let parent = (ui.tree as NSString).deletingLastPathComponent
                try await ui.click("pathbar.segment." + parent)
                try await ui.wait("the parent folder is shown") { ui.browser.path == parent }
            },
        ]
    }
}
#endif
