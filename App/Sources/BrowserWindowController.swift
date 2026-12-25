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
    private let fieldEditor: FieldEditor = {
        let editor = FieldEditor()
        editor.isFieldEditor = true
        return editor
    }()
    private(set) var filter = ""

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
        window.tabbingIdentifier = "browser"
        window.delegate = self
        window.contentViewController = makeSplitView()
        window.setContentSize(NSSize(width: 960, height: 600))
        window.center()
        configureToolbar()

        sidebar.onOpen = { [weak self] in self?.navigate(to: $0) }
        sidebar.onEject = { [weak self] in self?.eject($0) }
        sidebar.onDrop = { [weak self] in self?.receive($0, in: $1, isMove: $2) }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(volumeDisappeared), name: NSWorkspace.didUnmountNotification, object: nil
        )
        pathBar.onNavigate = { [weak self] in self?.navigate(to: $0, selecting: $1) }
        pathBar.onEndEditing = { [weak self] in self?.focusFileView() }
        pathBar.onOpenInTerminal = { Self.launchTerminal(in: [$0]) }
        area.onOpen = { [weak self] in self?.open($0) }
        area.onSort = { [weak self] in self?.sort(by: $0, ascending: $1) }
        area.onChange = { [weak self] in
            self?.updateStatus()
            self?.updateQuickLook()
        }
        area.drops.onSpringOpen = { [weak self] in self?.navigate(to: $0) }
        area.drops.onDrop = { [weak self] in self?.receive($0, in: $1, isMove: $2) }
        area.onRename = { [weak self] in self?.rename($0, to: $1) }
        statusBar.slider.target = self
        statusBar.slider.action = #selector(iconSizeChanged)
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged), name: Preferences.didChange, object: nil
        )
        showCurrentFolder()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }

    func windowDidMove(_ notification: Notification) { AppDelegate.shared.sessionChanged() }

    func windowDidEndLiveResize(_ notification: Notification) { AppDelegate.shared.sessionChanged() }

    /// The plus button in the tab bar.
    override func newWindowForTab(_ sender: Any?) { AppDelegate.shared.newTab(sender) }

    @objc func closeAllTabs(_ sender: Any?) {
        for tab in window?.tabGroup?.windows ?? [window].compactMap(\.self) { tab.performClose(sender) }
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { OperationCenter.shared.undoManager }

    func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? {
        client is NSTextField ? fieldEditor : nil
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
        sidebar.currentPath = path
        window?.title = PathSegment.segments(of: path).last!.name
        filter = ""
        searchField?.stringValue = ""
        area.show(
            path, options: listingOptions(), mode: viewSettings.mode, iconSize: viewSettings.iconSize, selecting: ids
        )
        showViewSettings()
        focusFileView()
        updateFreeSpace()
        AppDelegate.shared.sessionChanged()
    }

    func focusFileView() {
        window?.makeFirstResponder(area.fileView)
    }

    @objc func editPath(_ sender: Any?) {
        pathBar.beginEditing()
    }

    static func launchTerminal(in folders: [String]) {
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
            } else if entry.isAlias, let resolved = try? URL(resolvingAliasFileAt: entry.url) {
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

    // MARK: View settings

    var viewSettings: ViewSettings {
        get { Preferences.viewSettings[path] }
        set {
            Preferences.viewSettings[path] = newValue
            area.setMode(newValue.mode, iconSize: newValue.iconSize)
            area.setOptions(listingOptions())
            showViewSettings()
        }
    }

    private func showViewSettings() {
        statusBar.slider.isHidden = viewSettings.mode != .icons
        statusBar.slider.doubleValue = viewSettings.iconSize
        viewSwitch?.selectedIndex = viewSettings.mode == .list ? 0 : 1
    }

    @objc func showList(_ sender: Any?) { viewSettings.mode = .list }

    @objc func showIcons(_ sender: Any?) { viewSettings.mode = .icons }

    @objc func switchView(_ sender: NSToolbarItemGroup) {
        viewSettings.mode = sender.selectedIndex == 0 ? .list : .icons
    }

    @objc func iconSizeChanged(_ sender: NSSlider) { viewSettings.iconSize = sender.doubleValue.rounded() }

    @objc func enlargeIcons(_ sender: Any?) { scaleIcons(by: 1.25) }

    @objc func shrinkIcons(_ sender: Any?) { scaleIcons(by: 0.8) }

    private func scaleIcons(by factor: Double) {
        let sizes = ViewSettings.iconSizes
        viewSettings.iconSize = min(max((viewSettings.iconSize * factor).rounded(), sizes.lowerBound), sizes.upperBound)
    }

    // MARK: Filter

    @objc func findInFolder(_ sender: Any?) {
        searchItem?.beginSearchInteraction()
        window?.makeFirstResponder(searchField)
    }

    func setFilter(_ text: String) {
        filter = text
        area.setOptions(listingOptions())
    }

    private func listingOptions() -> ListingOptions {
        ListingOptions(
            sortKey: viewSettings.sortKey, ascending: viewSettings.ascending,
            foldersFirst: Preferences.foldersFirst, showHidden: Preferences.showHidden,
            filter: filter
        )
    }

    @objc private func preferencesChanged() {
        area.setMode(viewSettings.mode, iconSize: viewSettings.iconSize)
        area.setOptions(listingOptions())
        showViewSettings()
    }

    /// Explains why the folder is gone, instead of still showing its entries.
    @objc private func volumeDisappeared(_ notification: Notification) {
        guard let volume = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL,
              path == volume.path || path.hasPrefix(volume.path + "/") else { return }
        Task { [folder = area.folder] in await folder.refresh(changed: nil) }
    }

    private func sort(by key: SortKey, ascending: Bool) {
        var settings = viewSettings
        settings.sortKey = key
        settings.ascending = ascending
        viewSettings = settings
    }

    /// Choosing the current sort column again reverses the order, as a click on its header does.
    @objc func sortByMenuItem(_ sender: NSMenuItem) {
        let key = SortKey(rawValue: sender.representedObject as! String)!
        sort(by: key, ascending: key == viewSettings.sortKey ? !viewSettings.ascending : true)
    }

    @objc func toggleFoldersFirst(_ sender: Any?) { Preferences.foldersFirst.toggle() }

    @objc func toggleHiddenFiles(_ sender: Any?) { Preferences.showHidden.toggle() }

    @objc func toggleColumn(_ sender: NSMenuItem) {
        let column = area.listView.tableColumn(withIdentifier: .init(sender.representedObject as! String))
        column?.isHidden.toggle()
    }

    // MARK: Status bar

    private func updateStatus() {
        let selected = area.selectedEntries
        let count = area.selection.order.count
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
        let name = item.representedObject as? String
        switch item.action {
        case #selector(showList): item.state = viewSettings.mode == .list ? .on : .off
        case #selector(showIcons): item.state = viewSettings.mode == .icons ? .on : .off
        case #selector(toggleHiddenFiles): item.state = Preferences.showHidden ? .on : .off
        case #selector(toggleFoldersFirst): item.state = Preferences.foldersFirst ? .on : .off
        case #selector(sortByMenuItem): item.state = name == viewSettings.sortKey.rawValue ? .on : .off
        case #selector(toggleColumn):
            item.state = area.listView.tableColumn(withIdentifier: .init(name!))?.isHidden == false ? .on : .off
        default: updateTitle(of: item)
        }
        return isEnabled(item.action)
    }

    func isEnabled(_ action: Selector?) -> Bool {
        // While a text is edited, these shortcuts belong to the text field.
        let isEditingText = window?.firstResponder is NSText
        if let isEnabled = isFileCommandEnabled(action) ?? isItemCommandEnabled(action) { return isEnabled && !isEditingText }
        switch action {
        case #selector(goBack): return history.canGoBack
        case #selector(goForward): return history.canGoForward
        case #selector(enlargeIcons), #selector(shrinkIcons): return viewSettings.mode == .icons
        case #selector(toggleColumn): return viewSettings.mode == .list
        case #selector(goUp): return path != "/" && !isEditingText
        case #selector(openSelection), #selector(toggleQuickLook): return !area.selection.selected.isEmpty && !isEditingText
        default: return true
        }
    }

    // MARK: Layout

    private func makeSplitView() -> NSSplitViewController {
        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 180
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
        split.splitView.setPosition(210, ofDividerAt: 0)
        // Remembers the width of the sidebar.
        if !LaunchOptions.current.isTesting { split.splitView.autosaveName = "browser" }
        return split
    }
}
