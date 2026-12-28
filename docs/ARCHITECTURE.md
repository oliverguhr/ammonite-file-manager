# Architecture

Ammonite consists of two Swift packages.

```
AmmoniteCore/     Logic without UI dependencies, covered by unit tests
App/Sources/      The app: views and controllers, AppKit only
App/UITests/      UI tests, compiled into debug builds
App/Resources/    Localized strings and the app icon
scripts/          Build, fixtures, UI tests, snapshots, smoke test, check of the translation, app icon
```

`Package.swift` in the root builds the executable, `scripts/build.sh` assembles and signs the bundle.

## AmmoniteCore

- `DirectoryReader` reads a folder into `FileEntry` values and reports precisely why it cannot.
- `FolderModel` holds the entries of one folder and its expanded subfolders as a tree of `FileNode`s.
  It reads and sorts off the main thread and publishes the result on it. A newer change always wins
  over an older one that is still being sorted.
- `ListingOptions` sorts and filters. `ViewSettingsStore` remembers the settings per folder.
- `FolderWatcher` wraps FSEvents and reports which folders changed.
- `SelectionModel` decides what is selected. It is a value type: a selection rectangle, for example,
  is computed again from the state before the drag on every mouse movement.
- `TypeAhead` collects typed characters and finds the entry they lead to.
- `FileOperation` describes a change of files, `FileOperationRunner` performs it on the current thread,
  `FileOperationQueue` runs it in the background. `OperationControl` carries progress out and the
  request to cancel in. The runner reports every step as a `Change`; reverting these undoes the
  operation, and reverting the changes of that redoes it.
- `NavigationHistory`, `PathInput`, `PathCompleter` and `PathSegment` contain the logic behind the
  back button and the path bar.

## App

- `AppDelegate` owns the browser windows. Every tab is a window with its own controller.
- `Session` describes the open windows with their tabs and folders. `AppDelegate` saves it after changes
  and restores it on launch.
- `BrowserWindowController` connects the parts of one window and handles its menu commands.
- `FileAreaController` shows the contents of one folder. It handles mouse and keyboard for every view
  that conforms to `FileView`, so that input is interpreted in one place only. Views translate
  between points and entries and render the selection.
- `ListView` is an `NSOutlineView`, `IconView` an `NSCollectionView` with a layout that computes every
  position, so that it does not slow down with the number of entries.
- `IconProvider` and `ThumbnailProvider` load images off the main thread and cache them.
- `OperationCenter` runs the file operations of all windows and owns the undo history. It shows
  `ProgressPanel`, the conflict dialog and the error report. `BrowserWindowController` starts operations
  in `FileCommands.swift`; `FileClipboard` exchanges files with other apps.
- `DropController` handles files dragged over a file view for both views; `DropRules` in the core decides
  between copying and moving. `FileAreaController` is the source of drags.
- `QuickLook.swift` and `ItemCommands.swift` extend `BrowserWindowController` with Quick Look, Open With,
  Get Info, Share and the context menu. `InfoWindowController` and `SettingsWindowController` have
  windows of their own.
- `SidebarViewController` and `PathBar` report navigation requests through closures.
- `Preferences` contains the settings of the whole app. UI tests use a separate, empty set.
- `NSControl.describe` in `Accessibility.swift` sets accessibility identifiers and labels. Use it for every
  control, because macOS presents the cell of a control, which does not inherit them.
- `MainMenu` builds the menu bar. Commands travel along the responder chain.

## UI tests

`scripts/ui-test.sh` starts the debug build with `--ui-test`. `UITestRunner` runs the tests inside
the app, and `UIDriver` posts mouse and keyboard events to the event queue, finds views by their
accessibility identifier and captures the windows. `TestApplication` makes the result independent of
whether the app has the focus.

`scripts/snapshot.sh` uses the same infrastructure with `--snapshot`: it draws the states listed in
`UITestRunner.snapshots` in both appearances and in either language.
