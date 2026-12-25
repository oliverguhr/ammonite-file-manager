import AppKit
import QuickLookUI

/// Previews the selection in the panel that all apps share.
extension BrowserWindowController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    @objc func toggleQuickLook(_ sender: Any?) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible { panel.orderOut(nil) } else { panel.makeKeyAndOrderFront(nil) }
    }

    /// Shows the new selection while the panel is open.
    func updateQuickLook() {
        guard QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(), panel.isVisible,
              panel.dataSource === self else { return }
        panel.reloadData()
    }

    // The panel calls these on the main thread, but they are declared without an actor.
    nonisolated override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    nonisolated override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            QLPreviewPanel.shared().dataSource = self
            QLPreviewPanel.shared().delegate = self
        }
    }

    nonisolated override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            QLPreviewPanel.shared().dataSource = nil
            QLPreviewPanel.shared().delegate = nil
        }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { area.selectedEntries.count }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        area.selectedEntries[index].url as NSURL
    }

    /// The arrow keys step through several selected items inside of the panel; with a single one they
    /// move the selection in the window behind it.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, area.selection.selected.count <= 1,
              let key = event.specialKey, [.upArrow, .downArrow, .leftArrow, .rightArrow].contains(key) else { return false }
        area.fileView.keyDown(with: event)
        return true
    }

    func previewPanel(_ panel: QLPreviewPanel!, sourceFrameOnScreenFor item: (any QLPreviewItem)!) -> NSRect {
        guard let path = item.previewItemURL?.path, let icon = area.fileView.cell(for: path)?.iconView,
              icon.visibleRect.width > 0, let window else { return .zero }
        return window.convertToScreen(icon.convert(icon.bounds, to: nil))
    }
}
