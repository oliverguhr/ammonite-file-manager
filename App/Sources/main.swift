import AppKit

#if DEBUG
if LaunchOptions.current.isTesting { TestApplication.install() }
#endif

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
