# Ammonite

Ammonite is a single-pane file manager for macOS. It feels like a native Mac app and follows the
interaction model of GNOME Nautilus. It exists for two reasons that Finder does not satisfy:

1. The path of the current folder is visible at all times and can be edited directly.
2. Selection with mouse and keyboard behaves identically in every view.

## Status

Version 0.1.0 is in development and not usable yet.

| Milestone | State |
|---|---|
| 1. Scaffold | done |
| 2. Browsing | done |
| 3. Selection and icon view | done |
| 4. File operations | done |
| 5. Integration | open |
| 6. Polish | open |

What works today: browsing folders as a list or as icons, the editable path bar, identical selection
in both views, sorting, filtering, hidden files, automatic refresh, and all file operations with
progress, conflict dialog and undo. Files cannot be changed yet.
[docs/PLAN.md](docs/PLAN.md) lists every step, [docs/TESTING.md](docs/TESTING.md) what has been
verified and what has not.

<!-- PLACEHOLDER: screenshots of the list view and the icon view go here -->

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N | New window |
| ⌘[ / ⌘] | Back / forward |
| ⌘↑ | Enclosing folder |
| ⌘↓, ⌘O, double-click | Open |
| ⇧⌘H | Home folder |
| ⌘L | Edit the path |
| ⌘1 / ⌘2 | List view / icon view |
| ⌘+ / ⌘- | Larger / smaller icons |
| ⌘F | Filter the current folder; Escape removes the filter |
| ⇧⌘. | Show or hide hidden files |
| Return or F2 | Rename |
| ⇧⌘N | New folder |
| ⌘C / ⌘X / ⌘V | Copy, mark for moving, paste |
| ⌥⌘V | Move the copied items here |
| ⌘D | Duplicate |
| ⌃⌘A | Make alias |
| ⌘⌫ | Move to Trash |
| ⌘Z / ⇧⌘Z | Undo / redo |
| Arrow keys, with ⇧ to extend | Move the selection |
| ⌘A / Escape | Select everything / nothing |
| Letters and digits | Jump to the first matching entry |
| → / ← | Expand / collapse the selected folder in the list |

macOS moves ⌘[ and ⌘] to other keys on keyboards that have no bracket keys; the Go menu shows the
shortcuts that apply.

## Requirements

- macOS 27 or later
- Swift 6.2 or later, from Xcode 27 or the Command Line Tools (`xcode-select --install`)

## Build and run

```sh
scripts/build.sh                    # builds build/Ammonite.app
open build/Ammonite.app
```

`build/Ammonite.app/Contents/MacOS/Ammonite --open <folder>` opens a single window on a folder and
skips state restoration.

## Tests

```sh
swift test --package-path AmmoniteCore    # unit tests
scripts/ui-test.sh                        # UI tests on a temporary fixture tree
scripts/smoke-test.sh                     # launches the built app for ten seconds
```

The UI tests run locally before a release and are not part of CI.

## Permissions

Ammonite is not sandboxed, because a sandboxed app can only reach folders that the user picks one by
one in an open panel, which defeats the purpose of a file manager. macOS still protects some folders,
such as Desktop, Documents, Downloads, other apps' data and the Trash, and asks for access when
Ammonite opens them for the first time. To grant access to everything at once, add Ammonite under
System Settings > Privacy & Security > Full Disk Access.

Builds are signed ad hoc. macOS ties permissions to the signature, so it may ask again after a
rebuild. There are no notarized downloads: build from source, or approve a build you received from
someone else under System Settings > Privacy & Security.

## Scope

Ammonite deliberately has no dual-pane layout, no remote protocols, no column view, no system-wide
search and no command that deletes files permanently. The full list is in section 2 of the
[specification](SPEC.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). The code is explained in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## License

[MIT](LICENSE)
