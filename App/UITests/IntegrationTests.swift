#if DEBUG
import AppKit
import QuickLookUI

/// Quick Look, drag and drop, menus, tabs, sidebar and the secondary windows.
extension UITestRunner {
    static var integrationTests: [Test] {
        [
            Test(name: "Quick Look follows the selection") { ui in
                try await ui.click("entry.notes.md")
                try await ui.key(UIDriver.Key.space)
                let panel = QLPreviewPanel.shared()!
                try await ui.wait("the panel opens") { panel.isVisible && panel.dataSource === ui.browser }
                try ui.expectEqual(panel.currentPreviewItem?.previewItemURL?.lastPathComponent, "notes.md")
                try await ui.settle(700)
                await ui.screenshot("panel", of: panel)
                try await ui.key(UIDriver.Key.down)
                try await ui.wait("the next file") {
                    panel.currentPreviewItem?.previewItemURL?.lastPathComponent == "readme.txt"
                }
                try ui.expectEqual(ui.selectedNames, ["readme.txt"])
                try await ui.click("entry.image.png")
                try await ui.click("entry.readme.txt", .command)
                try await ui.wait("both are shown") { panel.dataSource?.numberOfPreviewItems(in: panel) == 2 }
                try await ui.key("y", .command)
                // The panel waits for its closing animation, which never ends while the display sleeps.
                if CGDisplayIsAsleep(CGMainDisplayID()) == 0 {
                    try await ui.wait("the panel closes") { !panel.isVisible }
                }
            },
            Test(name: "Drop files in both views") { ui in
                let files = ["a.txt": "A", "b.txt": "B"]
                let folder = try await ui.openFolder("drop", files: files.merging(["c.txt": "C"]) { $1 })
                try FileManager.default.createDirectory(atPath: folder + "/target", withIntermediateDirectories: true)
                try await ui.wait("the folder appears") { ui.names.contains("target") }
                let area = ui.browser.area
                for (view, name) in [("1", "a.txt"), ("2", "b.txt")] {
                    try await ui.key(view, .command)
                    try await ui.click("entry." + name)
                    let point = ui.center(of: try await ui.element("entry.target"))
                    let info = FakeDraggingInfo([folder + "/" + name], at: point)
                    let target = area.fileView
                    try ui.expectEqual(target.draggingUpdated(info), .move, "files move within a volume")
                    try ui.expect(ui.find("drop-highlight") != nil, "the folder is highlighted")
                    await ui.screenshot(view == "1" ? "list" : "icons")
                    info.draggingSourceOperationMask = .copy
                    try ui.expectEqual(target.draggingUpdated(info), .copy, "Option copies")
                    info.draggingSourceOperationMask = .generic
                    try ui.expectEqual(target.draggingUpdated(info), .generic, "Command moves")
                    let own = FakeDraggingInfo([folder + "/target"], at: point)
                    try ui.expectEqual(target.draggingUpdated(own), [], "a folder does not go into itself")
                    try ui.expect(target.performDragOperation(info), "the drop is accepted")
                    target.draggingEnded(info)
                    try await ui.wait("moved") { FileManager.default.fileExists(atPath: folder + "/target/" + name) }
                    try ui.expect(ui.find("drop-highlight") == nil, "the highlight disappears")
                }
                try ui.expectEqual(area.draggingItems(in: area.fileView, start: .zero).count, 0)
                try await ui.key("a", .command)
                let items = area.draggingItems(in: area.fileView, start: .zero)
                try ui.expectEqual(items.map { ($0.item as? NSURL)?.lastPathComponent }, ["target", "c.txt"])
            },
            Test(name: "Folders spring open") { ui in
                let point = ui.center(of: try await ui.element("entry.Beta"))
                let info = FakeDraggingInfo([ui.tree + "/readme.txt"], at: point)
                try ui.expectEqual(ui.browser.area.fileView.draggingEntered(info), .move)
                try await ui.waitForFolder(ui.tree + "/Beta")
                await ui.screenshot("opened")
                ui.browser.area.fileView.draggingExited(info)
                try ui.expect(ui.find("drop-highlight") == nil, "nothing is highlighted")
            },
        ]
    }
}

/// Stands in for the window server, which performs real drags and cannot be automated.
final class FakeDraggingInfo: NSObject, NSDraggingInfo {
    var draggingSourceOperationMask: NSDragOperation = [.copy, .move, .generic]
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingLocation: NSPoint
    var draggingDestinationWindow: NSWindow? { nil }
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    init(_ paths: [String], at point: NSPoint) {
        draggingLocation = point
        draggingPasteboard.writeObjects(paths.map { URL(filePath: $0) as NSURL })
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
#endif
