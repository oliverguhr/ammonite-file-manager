<img src="docs/icon.png" width="128" alt="Ammonite shell on a blue folder">

# Ammonite

Ammonite is a single-pane file manager for macOS. It feels like a native Mac app and follows the
interaction model of GNOME Nautilus. 

<img src="docs/screenshot-list.png" width="830" alt="List view with an expanded folder, three selected files and the path of the folder above the list">

<img src="docs/screenshot-icons.png" width="830" alt="Icon view in dark mode with thumbnails of pictures, three of them selected">

## Status

Version 0.1.0 is in development. Try it on files that you have a backup of.

| Milestone | State |
|---|---|
| 1. Scaffold | done |
| 2. Browsing | done |
| 3. Selection and icon view | done |
| 4. File operations | done |
| 5. Integration | done |
| 6. Polish | done |

All features below are implemented and covered by automated tests. What these tests cannot reach, above
all everything that involves other apps, still needs a manual check: dragging to and from Finder, promised
files, sharing, and real network volumes.
[docs/PLAN.md](docs/PLAN.md) lists every step, [docs/TESTING.md](docs/TESTING.md) what has been
verified and what has not.

## Features

- **Path bar** that is always visible: click a segment to go there, or press ⌘L to edit the path as text
  with completion.
- **List view** with sortable columns and folders that expand in place, **icon view** with thumbnails.
  View and sort order are remembered for every folder.
- **Selection** with clicks, ⌘, ⇧, arrow keys and a rectangle, exactly the same in both views.
- **File operations** with progress, remaining time and cancel: copy, move, rename, duplicate, new folder,
  alias, compress and move to Trash. A dialog resolves name conflicts, and everything can be undone.
- **Never deletes anything:** removed and replaced files go to the Trash.
- **Quick Look, drag and drop, Open With, Share** and a clipboard shared with Finder.
- **Sidebar** with favorites, standard folders and volumes; tabs and multiple windows.
- **Filter** for the current folder, type-ahead and automatic refresh when files change.
- **Restores** windows, tabs and folders on the next launch.
- **Large folders:** 50,000 entries open in about a second.
- **English and German**, light and dark mode, VoiceOver labels and full keyboard control.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N / ⌘T | New window / new tab |
| ⌘W / ⇧⌘W | Close the tab / all tabs |
| ⌘[ / ⌘] | Back / forward |
| ⌘↑ | Enclosing folder |
| ⌘↓, ⌘O, double-click | Open |
| ⇧⌘H | Home folder |
| ⌘L | Edit the path |
| ⌘1 / ⌘2 | List view / icon view |
| ⌘+ / ⌘- | Larger / smaller icons |
| Space, ⌘Y | Quick Look |
| ⌘I | Get Info |
| ⌥⌘C | Copy the path |
| ⌘R | Show in Finder |
| ⌃⌘T | Add to or remove from the favorites |
| ⌘E | Eject the volume |
| ⌘. | Cancel all file operations |
| Return in the sidebar | Open the selected folder |
| ⌘, | Settings |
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
scripts/snapshot.sh                       # draws all important states into build/snapshots/
scripts/check-localization.sh             # finds missing German translations
swift scripts/draw-icon.swift             # draws the app icon again after changing the script
```

The UI tests run locally before a release and are not part of CI. They run inside the debug build and are
not XCUITests; [docs/DECISIONS.md](docs/DECISIONS.md) explains why.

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
