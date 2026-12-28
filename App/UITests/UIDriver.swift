#if DEBUG
import AmmoniteCore
import AppKit
import ScreenCaptureKit

struct UITestFailure: Error, CustomStringConvertible {
    let description: String
}

/// Drives the app with synthesized events that take the normal way through the event queue.
///
/// Elements are addressed by their accessibility identifier.
final class UIDriver {
    let test: String
    let tree: String
    private let output: String
    private var stepNumber = 0

    init(test: String, tree: String, output: String) {
        self.test = test
        self.tree = tree
        self.output = output
    }

    var delegate: AppDelegate { NSApp.delegate as! AppDelegate }
    /// The browser window that currently receives the events.
    var browser: BrowserWindowController {
        (NSApp.keyWindow?.windowController ?? NSApp.mainWindow?.windowController) as? BrowserWindowController
            ?? NSApp.orderedWindows.compactMap { $0.windowController as? BrowserWindowController }.first!
    }
    var window: NSWindow { browser.window! }

    /// Closes all windows and opens a single one on the fixture tree.
    func reset(_ appearance: NSAppearance.Name = .aqua) async throws {
        NSApp.appearance = NSAppearance(named: appearance)
        await OperationCenter.shared.cancelAll()
        // Tabs in the background are not visible.
        for browser in delegate.windowControllers { browser.window?.close() }
        for window in NSApp.windows where window.isVisible && !(window is NSPanel) { window.close() }
        // Earlier tests may have changed how the tree is shown.
        Preferences.standardView = ViewSettings()
        Preferences.viewSettings[tree] = Preferences.standardView
        delegate.openWindow(at: tree)
        try await wait("the window is key") { self.window.isKeyWindow }
        (NSApp as? TestApplication)?.markKeyWindow()
        try await waitForFolder(tree)
    }

    /// Creates a folder with the given files next to the shared tree and shows it.
    @discardableResult
    func openFolder(_ name: String, files: [String: String] = [:], listed: Int? = nil) async throws -> String {
        let folder = volume + "/" + name
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for (file, content) in files { try write(content, toFile: folder + "/" + file) }
        browser.navigate(to: folder)
        try await waitForFolder(folder)
        try await wait("the files are listed") { self.names.count == listed ?? files.count }
        return folder
    }

    /// The temporary disk image that contains the fixture tree.
    var volume: String { (tree as NSString).deletingLastPathComponent }

    func write(_ content: String, toFile path: String) throws {
        try Data(content.utf8).write(to: URL(filePath: path))
    }

    func content(_ path: String) -> String? { try? String(contentsOfFile: path, encoding: .utf8) }

    // MARK: Expectations

    func expect(_ condition: Bool, _ message: String, line: Int = #line) throws {
        if !condition { throw UITestFailure(description: "\(message) (line \(line))") }
    }

    func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", line: Int = #line) throws {
        try expect(actual == expected, "\(message) expected \(expected), got \(actual)", line: line)
    }

    /// Polls until the condition holds, so that tests never sleep longer than necessary.
    func wait(
        _ message: String, timeout: Duration = .seconds(5), line: Int = #line, until condition: () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { throw UITestFailure(description: "Timeout: \(message) (line \(line))") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Lets the app handle all posted events and draw.
    func settle(_ milliseconds: Int = 60) async throws {
        try await Task.sleep(for: .milliseconds(milliseconds))
    }

    // MARK: Elements

    func find(_ identifier: String, in window: NSWindow? = nil) -> NSView? {
        func search(_ view: NSView) -> NSView? {
            if view.accessibilityIdentifier() == identifier, !view.isHiddenOrHasHiddenAncestor { return view }
            for child in view.subviews { if let match = search(child) { return match } }
            return nil
        }
        guard let root = (window ?? self.window).contentView?.superview else { return nil }
        return search(root)
    }

    /// Waits for a dialog that is attached to the window.
    func sheet(line: Int = #line) async throws -> NSWindow {
        try await wait("a dialog appears", line: line) { self.window.attachedSheet?.isVisible == true }
        try await settle(300)
        return window.attachedSheet!
    }

    func element(_ identifier: String, in window: NSWindow? = nil, line: Int = #line) async throws -> NSView {
        try await wait("element \(identifier)", line: line) { self.find(identifier, in: window) != nil }
        return find(identifier, in: window)!
    }

    // MARK: Mouse

    func click(
        _ identifier: String, _ modifiers: NSEvent.ModifierFlags = [], count: Int = 1, right: Bool = false,
        in window: NSWindow? = nil, line: Int = #line
    ) async throws {
        let view = try await element(identifier, in: window, line: line)
        view.scrollToVisible(view.bounds)
        try await wait("\(identifier) is hittable", line: line) { self.isHittable(view) }
        // Destructive buttons ignore the click that activates an app, and a test app is never active
        // while the screen is locked.
        if let button = view as? NSButton, !button.acceptsFirstMouse(for: nil), (NSApp as? TestApplication)?.isReallyActive == false {
            button.performClick(nil)
            return try await settle()
        }
        try await click(at: center(of: view), modifiers, count: count, right: right, in: view.window)
    }

    private func isHittable(_ view: NSView) -> Bool {
        guard let window = view.window, !visibleBounds(of: view).isEmpty else { return false }
        window.layoutIfNeeded()
        guard let hit = window.contentView?.superview?.hitTest(center(of: view)) else { return false }
        return hit === view || hit.isDescendant(of: view)
    }

    /// `visibleRect` can be larger than the bounds, because views do not clip by default.
    private func visibleBounds(of view: NSView) -> NSRect {
        view.visibleRect.intersection(view.bounds)
    }

    func center(of view: NSView) -> NSPoint {
        let visible = visibleBounds(of: view)
        return view.convert(NSPoint(x: visible.midX, y: visible.midY), to: nil)
    }

    func click(
        at point: NSPoint, _ modifiers: NSEvent.ModifierFlags = [], count: Int = 1, right: Bool = false,
        in window: NSWindow? = nil
    ) async throws {
        let window = window ?? self.window
        for click in 1...count {
            post(right ? .rightMouseDown : .leftMouseDown, at: point, modifiers, count: click, in: window)
            post(right ? .rightMouseUp : .leftMouseUp, at: point, modifiers, count: click, in: window)
        }
        try await settle()
    }

    /// Presses, moves in steps and releases. `during` runs before the mouse button is released.
    func drag(
        from start: NSPoint, to end: NSPoint, _ modifiers: NSEvent.ModifierFlags = [],
        during: () async throws -> Void = {}
    ) async throws {
        post(.leftMouseDown, at: start, modifiers, in: window)
        for step in 1...8 {
            let part = CGFloat(step) / 8
            let point = NSPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)
            post(.leftMouseDragged, at: point, modifiers, in: window)
        }
        try await settle()
        try await during()
        post(.leftMouseUp, at: end, modifiers, in: window)
        try await settle()
    }

    private func post(
        _ type: NSEvent.EventType, at point: NSPoint, _ modifiers: NSEvent.ModifierFlags, count: Int = 1,
        in window: NSWindow
    ) {
        let event = NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1
        )!
        NSApp.postEvent(event, atStart: false)
    }

    // MARK: Keyboard

    enum Key {
        static let up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"
        static let enter = "\r", escape = "\u{1B}", tab = "\t", space = " ", backspace = "\u{7F}", f2 = "\u{F705}"
    }

    private static let keyCodes: [String: UInt16] = {
        var codes: [String: UInt16] = [
            Key.up: 126, Key.down: 125, Key.left: 123, Key.right: 124, Key.enter: 36, Key.escape: 53,
            Key.tab: 48, Key.space: 49, Key.backspace: 51, Key.f2: 120,
        ]
        // The keys for characters depend on the keyboard layout.
        for code in UInt16(0)..<51 {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
                  let character = NSEvent(cgEvent: event)?.charactersIgnoringModifiers else { continue }
            codes[character] = codes[character] ?? code
        }
        return codes
    }()

    func key(_ characters: String, _ modifiers: NSEvent.ModifierFlags = []) async throws {
        for isDown in [true, false] {
            // An event made from a key code looks exactly like one from the keyboard.
            if let code = Self.keyCodes[characters],
               let source = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown) {
                source.flags = CGEventFlags(rawValue: UInt64(modifiers.rawValue)).union(source.flags)
                NSApp.postEvent(NSEvent(cgEvent: source)!, atStart: false)
                continue
            }
            // Characters that need a modifier on the current keyboard layout.
            NSApp.postEvent(NSEvent.keyEvent(
                with: isDown ? .keyDown : .keyUp, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
            )!, atStart: false)
        }
        try await settle()
    }

    func type(_ text: String) async throws {
        for character in text { try await key(String(character)) }
    }

    // MARK: Menu bar

    /// Chooses a menu item by its path of titles, the way a click in the menu bar does.
    func menu(_ titles: String..., line: Int = #line) async throws {
        let item = try menuItem(titles, line: line)
        try expect(item.isEnabled, "menu item \(titles) is disabled", line: line)
        item.menu!.performActionForItem(at: item.menu!.index(of: item))
        try await settle()
    }

    func menuItem(_ titles: [String], line: Int = #line) throws -> NSMenuItem {
        var menu = NSApp.mainMenu
        var item: NSMenuItem?
        for title in titles {
            menu.map { $0.delegate?.menuNeedsUpdate?($0) }
            menu?.update()
            item = menu?.items.first { ($0.submenu?.title ?? $0.title) == title || $0.title == title }
            guard item != nil else { throw UITestFailure(description: "no menu item \(titles) (line \(line))") }
            menu = item?.submenu
        }
        return item!
    }

    // MARK: Evidence

    /// Saves an image of a window as it appears on screen.
    func screenshot(_ step: String, of target: NSWindow? = nil) async {
        let target = target ?? NSApp.keyWindow ?? window
        try? await settle(120)
        stepNumber += 1
        let name = "\(test)-\(String(format: "%02d", stepNumber))-\(step).png"
        let url = URL(filePath: output).appending(path: name.replacing(" ", with: "-"))
        // While the screen is locked or asleep, macOS captures windows without their translucent parts.
        let isOnScreen = target.occlusionState.contains(.visible) && LaunchOptions.current.snapshotOutput == nil
        let captured = isOnScreen ? try? await Self.capture(target) : nil
        let image = captured.map(NSBitmapImageRep.init) ?? Self.draw(target)
        try? image.representation(using: .png, properties: [:])?.write(to: url)
    }

    /// Lets AppKit draw a window without a screen. The materials of macOS come out white then, so
    /// everything translucent is drawn on the background color of the window instead.
    private static func draw(_ window: NSWindow) -> NSBitmapImageRep {
        let view = window.contentView!.superview!
        let image = bitmap(view.bounds.size)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = context
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            view.bounds.fill()
            guard let sidebar = (window.windowController as? BrowserWindowController)?.sidebar.view as? NSScrollView,
                  let list = sidebar.documentView as? NSOutlineView else {
                return view.displayIgnoringOpacity(view.bounds, in: context)
            }
            // The toolbar needs the other way of drawing, and the sidebar is added row by row.
            var pane: NSView = sidebar
            while let parent = pane.superview, !(parent is NSSplitView) { pane = parent }
            pane.alphaValue = 0
            let rest = bitmap(view.bounds.size)
            view.cacheDisplay(in: view.bounds, to: rest)
            pane.alphaValue = 1
            rest.draw(in: view.bounds)
            list.enumerateAvailableRowViews { row, _ in
                guard let cell = row.view(atColumn: 0) as? NSView else { return }
                let content = bitmap(cell.bounds.size)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: content)
                // The highlight of a selected row is translucent, too.
                (row.isSelected ? NSColor.unemphasizedSelectedContentBackgroundColor : .windowBackgroundColor).setFill()
                cell.bounds.fill()
                cell.displayIgnoringOpacity(cell.bounds, in: NSGraphicsContext.current!)
                NSGraphicsContext.restoreGraphicsState()
                content.draw(in: cell.convert(cell.bounds, to: nil))
            }
        }
        return image
    }

    private static func bitmap(_ size: NSSize) -> NSBitmapImageRep {
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        image.size = size
        return image
    }

    /// Captures one of the app's own windows, which needs no screen recording permission.
    private static func capture(_ window: NSWindow) async throws -> CGImage? {
        let content = try await SCShareableContent.currentProcess
        guard let match = content.windows.first(where: { Int($0.windowID) == window.windowNumber }) else { return nil }
        let configuration = SCStreamConfiguration()
        configuration.width = Int(window.frame.width * 2)
        configuration.height = Int(window.frame.height * 2)
        configuration.showsCursor = false
        return try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: match), configuration: configuration
        )
    }

    func write(_ text: String, to name: String) throws {
        try Data(text.utf8).write(to: URL(filePath: output).appending(path: name))
    }
}
#endif
