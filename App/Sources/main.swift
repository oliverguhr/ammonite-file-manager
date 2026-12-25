import AppKit

#if DEBUG
if LaunchOptions.current.uiTestOutput != nil { TestApplication.install() }
#endif

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
