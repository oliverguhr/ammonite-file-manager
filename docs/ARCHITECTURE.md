# Architecture

Ammonite consists of two Swift packages.

```
AmmoniteCore/     Logic without UI dependencies, covered by unit tests
App/Sources/      The app: views and controllers, AppKit only
App/UITests/      UI tests, compiled into debug builds
App/Resources/    Localized strings
scripts/          Build, fixtures, UI tests, smoke test
```

`Package.swift` in the root builds the executable, `scripts/build.sh` assembles and signs the bundle.

## AmmoniteCore

- `PathSegment` splits a path for the path bar and decides which segments to hide in a narrow window.

## App

- `AppDelegate` owns the browser windows. Every tab is a window with its own controller.
- `BrowserWindowController` connects the parts of one window and handles its menu commands.
- `SidebarViewController` and `PathBar` report navigation requests through closures.
- `MainMenu` builds the menu bar. Commands travel along the responder chain.

## UI tests

`scripts/ui-test.sh` starts the debug build with `--ui-test`. `UITestRunner` runs the tests inside
the app, and `UIDriver` posts mouse and keyboard events to the event queue, finds views by their
accessibility identifier and captures the windows. `TestApplication` makes the result independent of
whether the app has the focus.
