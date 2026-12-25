import AmmoniteCore
import AppKit

/// Controls one browser window (or tab): connects its parts and handles the menu commands.
final class BrowserWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    var onClose: ((BrowserWindowController) -> Void)?

    let sidebar = SidebarViewController()
    let pathBar = PathBar()
    let area = FileAreaController()
    let statusBar = StatusBar()
    private(set) var history: NavigationHistory
    var path: String { history.current }

    private var freeSpace = ""

    init(path: String) {
        history = NavigationHistory(path)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: true
        )
        super.init(window: window)
        window.minSize = NSSize(width: 560, height: 320)
        window.isRestorable = false
        window.delegate = self
        window.contentViewController = makeSplitView()
        window.setContentSize(NSSize(width: 960, height: 600))
        window.center()
        configureToolbar()

        sidebar.onOpen = { [weak self] in self?.navigate(to: $0) }
        pathBar.onNavigate = { [weak self] in self?.navigate(to: $0, selecting: $1) }
        pathBar.onEndEditing = { [weak self] in self?.focusFileView() }
        pathBar.onOpenInTerminal = { Self.openInTerminal([$0]) }
        area.onOpen = { [weak self] in self?.open($0) }
        area.onSort = { [weak self] in self?.sort(by: $0, ascending: $1) }
        area.onChange = { [weak self] in self?.updateStatus() }
        showCurrentFolder()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }

    // MARK: Navigation

    func navigate(to path: String, selecting ids: [FileEntry.ID] = []) {
        guard path != self.path else {
            area.select(ids)
            return
        }
        history.visit(path)
        showCurrentFolder(selecting: ids)
    }

    private func showCurrentFolder(selecting ids: [FileEntry.ID] = []) {
        pathBar.path = path
        window?.title = PathSegment.segments(of: path).last!.name
        area.show(path, options: ListingOptions(), selecting: ids)
        focusFileView()
        updateFreeSpace()
    }

    private func focusFileView() {
        window?.makeFirstResponder(area.fileView)
    }

    @objc func editPath(_ sender: Any?) {
        pathBar.beginEditing()
    }

    static func openInTerminal(_ folders: [String]) {
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.open(
            folders.map { URL(filePath: $0, directoryHint: .isDirectory) }, withApplicationAt: terminal,
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    @objc func goBack(_ sender: Any?) {
        history.goBack()
        showCurrentFolder()
    }

    @objc func goForward(_ sender: Any?) {
        history.goForward()
        showCurrentFolder()
    }

    /// Shows the enclosing folder and selects the folder it came from.
    @objc func goUp(_ sender: Any?) {
        navigate(to: (path as NSString).deletingLastPathComponent, selecting: [path])
    }

    @objc func goHome(_ sender: Any?) {
        navigate(to: NSHomeDirectory())
    }

    @objc func openSelection(_ sender: Any?) {
        area.open()
    }

    private func open(_ entries: [FileEntry]) {
        Task {
            var files: [URL] = []
            for entry in entries {
                if let folder = await Self.folder(behind: entry) {
                    // A window shows one folder; the others open in windows of their own.
                    if entries.count == 1 { navigate(to: folder) } else { AppDelegate.shared.openWindow(at: folder) }
                } else {
                    files.append(entry.url)
                }
            }
            for file in files { NSWorkspace.shared.open(file) }
        }
    }

    /// The folder to show for an entry, following symbolic links and Finder aliases.
    private static func folder(behind entry: FileEntry) async -> String? {
        if entry.isFolder { return entry.path }
        if entry.isPackage { return nil }
        return await Task.detached {
            let target: URL
            if entry.isSymbolicLink {
                // The path keeps the name of the link, as in a shell.
                target = entry.url
            } else if (try? entry.url.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true,
                      let resolved = try? URL(resolvingAliasFileAt: entry.url) {
                target = resolved
            } else {
                return nil
            }
            guard let resolved = DirectoryReader.entry(target.resolvingSymlinksInPath().path), resolved.isFolder else {
                return nil
            }
            return target.path
        }.value
    }

    private func sort(by key: SortKey, ascending: Bool) {
        var options = area.folder.options
        options.sortKey = key
        options.ascending = ascending
        area.setOptions(options)
    }

    // MARK: Status bar

    private func updateStatus() {
        let selected = area.selectedEntries
        let count = area.folder.visible.count
        var parts = [L("%lld items", count)]
        if !selected.isEmpty {
            let size = selected.compactMap(\.size).reduce(0, +)
            let hasFile = selected.contains { $0.size != nil }
            parts = [L("%lld of %lld selected", selected.count, count)]
            if hasFile { parts[0] += " (" + Format.size(size) + ")" }
        }
        if !freeSpace.isEmpty { parts.append(freeSpace) }
        statusBar.label.stringValue = parts.joined(separator: " — ")
        statusBar.isLoading = area.folder.isLoading
    }

    private func updateFreeSpace() {
        let path = path
        Task {
            let bytes = await Task.detached {
                try? URL(filePath: path).resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
            }.value
            guard path == self.path else { return }
            freeSpace = bytes.map { L("%@ available", Format.size(Int64($0))) } ?? ""
            updateStatus()
        }
    }

    // MARK: Menu

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        isEnabled(item.action)
    }

    func isEnabled(_ action: Selector?) -> Bool {
        // While a text is edited, these shortcuts belong to the text field.
        let isEditingText = window?.firstResponder is NSText
        switch action {
        case #selector(goBack): return history.canGoBack
        case #selector(goForward): return history.canGoForward
        case #selector(goUp): return path != "/" && !isEditingText
        case #selector(openSelection): return !area.selection.selected.isEmpty && !isEditingText
        default: return true
        }
    }

    // MARK: Layout

    private func makeSplitView() -> NSSplitViewController {
        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 160
        sidebarItem.maximumThickness = 320
        split.addSplitViewItem(sidebarItem)

        let content = NSViewController()
        content.view = NSView()
        content.addChild(area)
        for view in [pathBar, area.view, statusBar] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.view.addSubview(view)
        }
        let guide = content.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            pathBar.topAnchor.constraint(equalTo: guide.topAnchor),
            pathBar.heightAnchor.constraint(equalToConstant: PathBar.height),
            area.view.topAnchor.constraint(equalTo: pathBar.bottomAnchor),
            statusBar.topAnchor.constraint(equalTo: area.view.bottomAnchor),
            statusBar.heightAnchor.constraint(equalToConstant: StatusBar.height),
            statusBar.bottomAnchor.constraint(equalTo: content.view.bottomAnchor),
        ] + [pathBar, area.view, statusBar].flatMap {
            [$0.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
             $0.trailingAnchor.constraint(equalTo: guide.trailingAnchor)]
        })
        split.addSplitViewItem(NSSplitViewItem(viewController: content))
        return split
    }
}
