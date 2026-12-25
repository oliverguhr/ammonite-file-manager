#if DEBUG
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
    func reset() async throws {
        NSApp.appearance = NSAppearance(named: .aqua)
        for window in NSApp.windows where window.isVisible && !(window is NSPanel) { window.close() }
        delegate.openWindow(at: tree)
        try await wait("the window is key") { self.window.isKeyWindow }
    }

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

    func element(_ identifier: String, in window: NSWindow? = nil, line: Int = #line) async throws -> NSView {
        try await wait("element \(identifier)", line: line) { self.find(identifier, in: window) != nil }
        return find(identifier, in: window)!
    }

    // MARK: Mouse

    func click(
        _ identifier: String, _ modifiers: NSEvent.ModifierFlags = [], count: Int = 1, right: Bool = false,
        line: Int = #line
    ) async throws {
        let view = try await element(identifier, line: line)
        view.scrollToVisible(view.bounds)
        try await wait("\(identifier) is hittable", line: line) { self.isHittable(view) }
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

    private static let keyCodes: [String: UInt16] = [
        Key.up: 126, Key.down: 125, Key.left: 123, Key.right: 124, Key.enter: 36, Key.escape: 53,
        Key.tab: 48, Key.space: 49, Key.backspace: 51, Key.f2: 120,
    ]

    func key(_ characters: String, _ modifiers: NSEvent.ModifierFlags = []) async throws {
        var flags = modifiers
        if [Key.up, Key.down, Key.left, Key.right].contains(characters) { flags.formUnion([.function, .numericPad]) }
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: (NSApp.keyWindow ?? window).windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
                keyCode: Self.keyCodes[characters] ?? 0
            )!
            NSApp.postEvent(event, atStart: false)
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
        let image: NSBitmapImageRep
        if let captured = try? await Self.capture(target) {
            image = NSBitmapImageRep(cgImage: captured)
        } else {
            let view = target.contentView!.superview!
            image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: image)
        }
        try? image.representation(using: .png, properties: [:])?.write(to: url)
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
