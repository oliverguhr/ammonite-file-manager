import AmmoniteCore
import AppKit

/// Controls one browser window (or tab).
final class BrowserWindowController: NSWindowController, NSWindowDelegate {
    var onClose: ((BrowserWindowController) -> Void)?

    let sidebar = SidebarViewController()
    let pathBar = PathBar()
    private(set) var path: String

    init(path: String) {
        self.path = path
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: true
        )
        super.init(window: window)
        window.minSize = NSSize(width: 560, height: 320)
        window.isRestorable = false
        window.delegate = self
        window.toolbar = NSToolbar(identifier: "browser")
        window.toolbarStyle = .unified
        window.contentViewController = makeSplitView()
        window.setContentSize(NSSize(width: 960, height: 600))
        window.center()

        sidebar.onOpen = { [weak self] in self?.navigate(to: $0) }
        pathBar.onNavigate = { [weak self] in self?.navigate(to: $0) }
        navigate(to: path)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }

    func navigate(to newPath: String) {
        path = newPath
        pathBar.path = newPath
        window?.title = PathSegment.segments(of: newPath).last!.name
    }

    private func makeSplitView() -> NSSplitViewController {
        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 160
        sidebarItem.maximumThickness = 320
        sidebarItem.canCollapse = true
        split.addSplitViewItem(sidebarItem)

        let content = NSViewController()
        content.view = NSView()
        pathBar.translatesAutoresizingMaskIntoConstraints = false
        content.view.addSubview(pathBar)
        NSLayoutConstraint.activate([
            pathBar.topAnchor.constraint(equalTo: content.view.safeAreaLayoutGuide.topAnchor),
            pathBar.leadingAnchor.constraint(equalTo: content.view.safeAreaLayoutGuide.leadingAnchor),
            pathBar.trailingAnchor.constraint(equalTo: content.view.trailingAnchor),
            pathBar.heightAnchor.constraint(equalToConstant: PathBar.height),
        ])
        split.addSplitViewItem(NSSplitViewItem(viewController: content))
        return split
    }
}
