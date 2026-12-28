import AmmoniteCore
import AppKit
import UniformTypeIdentifiers

/// The commands that hand items over to other apps or describe them.
extension BrowserWindowController {
    /// The selection, or the folder itself when nothing is selected.
    private var targets: [FileEntry] {
        let selected = area.selectedEntries
        return selected.isEmpty ? DirectoryReader.entry(path).map { [$0] } ?? [] : selected
    }

    @objc func showInfo(_ sender: Any?) { InfoWindowController.show(targets.map(\.path)) }

    @objc func copyPath(_ sender: Any?) { FileClipboard.shared.write(text: targets.map(\.path).joined(separator: "\n")) }

    @objc func openInTerminal(_ sender: Any?) {
        // Files are represented by the folder that contains them.
        let folders = targets.map { $0.isDirectory ? $0.path : ($0.path as NSString).deletingLastPathComponent }
        Self.launchTerminal(in: NSOrderedSet(array: folders).array as! [String])
    }

    @objc func showInFinder(_ sender: Any?) { NSWorkspace.shared.activateFileViewerSelecting(targets.map(\.url)) }

    @objc func showPackageContents(_ sender: Any?) {
        if let package = area.selectedEntries.first { navigate(to: package.path) }
    }

    @objc func shareSelection(_ sender: Any?) {
        let entries = area.selectedEntries
        guard let last = area.selection.lead ?? entries.last?.id, !entries.isEmpty else { return }
        let view = area.fileView
        NSSharingServicePicker(items: entries.map(\.url))
            .show(relativeTo: view.frame(of: last) ?? view.visibleRect, of: view, preferredEdge: .minY)
    }

    // MARK: Open With

    @objc func openWithApp(_ sender: NSMenuItem) {
        if let app = sender.representedObject as? URL { open(area.selectedEntries, with: app) }
    }

    @objc func openWithOtherApp(_ sender: Any?) {
        let entries = area.selectedEntries
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = URL(filePath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = L("Open")
        panel.message = L("Choose an app to open the selected items with.")
        panel.beginSheetModal(for: window) { response in
            if response == .OK, let app = panel.url { self.open(entries, with: app) }
        }
    }

    private func open(_ entries: [FileEntry], with app: URL) {
        NSWorkspace.shared.open(
            entries.map(\.url), withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()
        )
    }

    /// Changes the default app for all files of the same type as the selected one.
    @objc func changeDefaultApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? URL, let entry = area.selectedEntries.first,
              let type = OpenWithMenu.type(of: entry) else { return }
        Task {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type)
            } catch {
                showError(L("The default app could not be changed"), error)
            }
        }
    }

    // MARK: Sidebar

    /// The folder that the favorites command adds or removes.
    private var favoriteCandidate: String? {
        guard let entry = targets.first, targets.count == 1 else { return nil }
        return entry.isFolder ? entry.path : nil
    }

    @objc func toggleFavorite(_ sender: Any?) {
        guard let folder = favoriteCandidate else { return }
        var favorites = Preferences.favorites
        if favorites.paths.contains(folder) {
            favorites.remove(folder)
        } else {
            favorites.insert([folder], at: favorites.paths.count)
        }
        Preferences.favorites = favorites
    }

    @objc func ejectVolume(_ sender: Any?) {
        if let volume = Volume.containing(path) { eject(volume) }
    }

    func eject(_ volume: Volume) {
        Task {
            do {
                try await volume.eject()
            } catch {
                showError(L("“%@” could not be ejected", volume.name), error)
            }
        }
    }

    private func showError(_ message: String, _ error: any Error) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = error.localizedDescription
        if let window { alert.beginSheetModal(for: window) }
    }

    // MARK: Validation

    /// Whether one of these commands makes sense right now; `nil` for all other commands.
    func isItemCommandEnabled(_ action: Selector?) -> Bool? {
        let selected = area.selection.selected.count
        return switch action {
        case #selector(shareSelection), #selector(openWithApp), #selector(openWithOtherApp): selected > 0
        case #selector(changeDefaultApp): selected == 1
        case #selector(showPackageContents): selected == 1 && area.selectedEntries.first?.isPackage == true
        case #selector(toggleFavorite): favoriteCandidate != nil
        case #selector(ejectVolume): Volume.containing(path)?.isEjectable == true
        case #selector(showInfo), #selector(copyPath), #selector(openInTerminal), #selector(showInFinder): true
        default: nil
        }
    }

    /// Commands whose title depends on what they act on.
    func updateTitle(of item: NSMenuItem) {
        switch item.action {
        case #selector(toggleFavorite):
            let isFavorite = favoriteCandidate.map(Preferences.favorites.paths.contains) ?? false
            item.title = isFavorite ? L("Remove from Favorites") : L("Add to Favorites")
        case #selector(ejectVolume):
            let volume = Volume.containing(path).flatMap { $0.isEjectable ? $0 : nil }
            item.title = volume.map { L("Eject “%@”", $0.name) } ?? L("Eject")
        default: break
        }
    }
}

/// The apps that can open the selected file. The list is put together when the menu opens.
final class OpenWithMenu: NSObject, NSMenuDelegate {
    private static let shared = OpenWithMenu()

    static func make() -> NSMenu {
        let menu = NSMenu(title: L("Open With"))
        menu.delegate = shared
        return menu
    }

    static func type(of entry: FileEntry) -> UTType? {
        (try? entry.url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let browser = NSApp.mainWindow?.windowController as? BrowserWindowController
        guard let entry = browser?.area.selectedEntries.first else {
            menu.add(L("Nothing Selected"), nil).isEnabled = false
            return
        }
        let standard = NSWorkspace.shared.urlForApplication(toOpen: entry.url)
        let others = NSWorkspace.shared.urlsForApplications(toOpen: entry.url).filter { $0 != standard }
            .map { (name: name(of: $0), url: $0) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let open = #selector(BrowserWindowController.openWithApp)
        if let standard {
            add(L("%@ (default)", name(of: standard)), standard, open, to: menu)
            menu.addItem(.separator())
        }
        for app in others { add(app.name, app.url, open, to: menu) }
        if !others.isEmpty { menu.addItem(.separator()) }
        menu.add(L("Other…"), #selector(BrowserWindowController.openWithOtherApp))
        guard !others.isEmpty, Self.type(of: entry) != nil else { return }
        let change = NSMenu(title: L("Change Default App for “%@”", entry.kind))
        for app in others { add(app.name, app.url, #selector(BrowserWindowController.changeDefaultApp), to: change) }
        menu.addSubmenu(change)
    }

    private func name(of app: URL) -> String {
        (FileManager.default.displayName(atPath: app.path) as NSString).deletingPathExtension
    }

    private func add(_ title: String, _ app: URL, _ action: Selector, to menu: NSMenu) {
        let item = menu.add(title, action)
        item.representedObject = app
        let icon = NSWorkspace.shared.icon(forFile: app.path)
        icon.size = NSSize(width: 16, height: 16)
        item.image = icon
    }
}

extension FileAreaController {
    /// The menu for an entry or, on empty space, for the shown folder. As in Finder, a right click on an
    /// entry that is not selected selects it first.
    func contextMenu(for event: NSEvent, in view: FileView) -> NSMenu? {
        view.window?.makeFirstResponder(view)
        typealias Browser = BrowserWindowController
        let menu = NSMenu()
        guard let id = view.entry(at: view.convert(event.locationInWindow, from: nil)) else {
            handle(.clear)
            menu.add(L("New Folder"), #selector(Browser.newFolder))
            menu.add(L("Paste"), #selector(Browser.paste(_:)))
            menu.addItem(.separator())
            menu.add(L("Get Info"), #selector(Browser.showInfo))
            menu.add(L("Copy Path"), #selector(Browser.copyPath))
            menu.add(L("Open in Terminal"), #selector(Browser.openInTerminal(_:)))
            menu.add(L("Show in Finder"), #selector(Browser.showInFinder))
            menu.removeShortcuts()
            return menu
        }
        if !selection.selected.contains(id) { handle(.click(id)) }
        menu.add(L("Open"), #selector(Browser.openSelection))
        menu.addSubmenu(OpenWithMenu.make())
        if selectedEntries.count == 1, selectedEntries[0].isPackage {
            menu.add(L("Show Package Contents"), #selector(Browser.showPackageContents))
        }
        menu.addItem(.separator())
        menu.add(L("Move to Trash"), #selector(Browser.moveToTrash))
        menu.addItem(.separator())
        menu.add(L("Get Info"), #selector(Browser.showInfo))
        menu.add(L("Rename"), #selector(Browser.renameSelection))
        menu.add(L("Duplicate"), #selector(Browser.duplicateSelection))
        menu.add(L("Make Alias"), #selector(Browser.makeAlias))
        menu.add(L("Compress"), #selector(Browser.compressSelection))
        menu.add(L("Quick Look"), #selector(Browser.toggleQuickLook))
        menu.addItem(.separator())
        menu.add(L("Cut"), #selector(Browser.cut(_:)))
        menu.add(L("Copy"), #selector(Browser.copy(_:)))
        menu.add(L("Copy Path"), #selector(Browser.copyPath))
        menu.add(L("Share…"), #selector(Browser.shareSelection))
        menu.addItem(.separator())
        menu.add(L("Open in Terminal"), #selector(Browser.openInTerminal(_:)))
        menu.add(L("Show in Finder"), #selector(Browser.showInFinder))
        menu.removeShortcuts()
        return menu
    }
}

private extension NSMenu {
    func removeShortcuts() {
        for item in items { item.keyEquivalent = "" }
    }
}
