# Testing

What was verified, how, and what still needs a person. The commands are listed in the
[README](../README.md#tests).

The UI tests are not XCUITests, because Xcode is not available on the development machine (see
[DECISIONS.md](DECISIONS.md)). They run inside the app and post real events to its event queue. They
cannot interact with other apps and do not test how macOS delivers hardware events.

## Milestone 1: Scaffold

- **Smoke test:** `scripts/smoke-test.sh` passed. The app opened a window and ran for ten seconds.
- **Verified by assertion:** sidebar and path bar are visible; clicking a segment navigates.
- **Verified by visual review:** `Window-shows-sidebar-and-path-bar` in light and dark mode: layout,
  sidebar icons, contrast.
- **Unverified:** everything else; the window has no file view yet.

Manual checklist:

1. Run `scripts/build.sh && open build/Ammonite.app`. A window on the home folder appears.
2. Click a folder in the sidebar. The path bar shows its path.
3. Click a segment of the path. The path bar shows the parent folder.

## Milestone 2: Browsing

- **Smoke test:** passed.
- **Unit tests:** reading folders and its errors, sorting, filtering, expansion, refresh, FSEvents,
  history, path input, completion, truncation, settings per folder, the selection table.
- **Verified by assertion (UI tests):** order of entries, status bar, double-click, ⌘↓, ⌘↑, ⌘[, ⌘],
  ⇧⌘H, symbolic links, expanding with the arrow keys, sorting by header and menu, memory per folder,
  hidden files, columns, automatic refresh with kept selection, and for the path bar: edit mode,
  Escape, invalid path without a dialog, completion, pasted path, segments, truncation.
- **Verified by visual review:** `List-shows-the-folder` (light and dark), `Folders-expand-in-place`,
  `Path-bar-edit-mode`, `Path-bar-marks-invalid-paths`, `Long-paths-are-truncated-in-the-middle`,
  `Empty-and-missing-folders-are-explained`, `Hidden-files-and-columns-can-be-toggled`. The review led
  to two changes: no striped rows behind messages, and a darker title for the current folder.
- **Unverified:** behavior on slow network volumes; the menu of a path segment opens on right-click
  (only its contents are checked); "Open in Terminal".

Manual checklist:

1. Open your home folder, sort by date, go to another folder and back. The order is remembered.
2. Press ⌘L, type `~/Lib`, press Tab and Return. The Library folder opens.
3. Press ⌘L, type nonsense and press Return. The path turns red, no dialog appears.
4. Make the window narrow in a deeply nested folder. Middle segments collapse into "…".
5. Right-click a path segment and choose "Open in Terminal".
6. Create a file in the shown folder with `touch` in Terminal. It appears within a second.

## Milestone 3: Selection and icon view

- **Smoke test:** passed.
- **Unit tests:** every row of the selection table with the same 31 cases for a list and for a grid,
  movement by rows, changes of the order, type-ahead.
- **Verified by assertion (UI tests):** `Selection table in list view` and `Selection table in icon
  view` run the same 18 cases with real mouse and keyboard events. They check the model and,
  independently, what the view renders. Also movement by rows, the rectangle, switching views, icon
  size, memory per folder, type-ahead and the filter.
- **Verified by visual review:** `Icon-view-shows-thumbnails` (light, dark, larger icons),
  `Selection-table-in-list-view`, `Selection-table-in-icon-view`, `Rectangle-is-drawn-while-dragging`,
  `Filter-narrows-the-folder`. The review led to one change: thumbnails of text files were white on
  white and now have a page frame.
- **Unverified:** scrolling while a rectangle is dragged beyond the edge of the view.

Manual checklist:

1. Switch to icons with ⌘2 and change the size with the slider in the status bar.
2. Click an entry, ⇧-click another one and press ⇧→ and ⇧←. The range grows and shrinks.
3. Repeat step 2 in the list with ⇧↓ and ⇧↑. The result is the same.
4. Drag a rectangle beyond the lower edge of the window in a long folder. The view scrolls along.
5. Type the beginning of a file name. The entry is selected.

## Milestone 4: File operations

- **Smoke test:** passed.
- **Unit tests:** every operation, all conflict decisions, names of copies, protected items, errors per
  item, undo and redo of every operation. `VolumeTests` uses a temporary HFS+ volume for moving between
  volumes, a full disk, cancelling halfway and the real Trash of that volume.
- **Verified by assertion (UI tests):** renaming in both views with Return, F2, Escape, undo and redo;
  ⌘⌫ in the name field edits the text; copy, cut, paste and move; the conflict dialog with every choice
  and "apply to all"; Trash and undo; new folder, duplicate, alias and compress; progress and cancel of
  a copy with 50,000 files; the error report.
- **Verified by visual review:** `Rename-in-both-views`, `Copy,-cut-and-paste`,
  `Conflicts-are-resolved-in-a-dialog`, `Progress-and-cancel`, `Errors-are-reported-and-the-rest-continues`,
  `New-folder,-duplicate,-alias-and-compress`. The review led to one change: aliases were listed with the
  kind of their target.
- **Incident:** while the tests for the conflict dialog were written, a broken `scripts/fixtures.sh`
  returned no tree, and the test worked in the parent folder of the repository instead. It created a
  folder named `conflict` there, which was removed again, and moved a few of its own small files named
  `b.txt` and `c.txt` to the Trash of the user. No other files were touched. Since then the script and
  the app refuse to run the tests outside of a fixture.
- **Unverified:** the exchange with Finder through the clipboard, the warning when quitting during an
  operation, network volumes and volumes without a Trash.

Manual checklist:

1. Copy a file in Finder and paste it in Ammonite with ⌘V, then the other way around.
2. Cut a file with ⌘X. It is shown dimmed. Paste it in another folder with ⌘V, then press ⌘Z.
3. Copy a large folder to another volume. A window shows progress and remaining time. Cancel it and
   check that the destination contains nothing new.
4. Paste a file into a folder that has one with the same name and try Replace, then ⌘Z.
5. Start a large copy and press ⌘Q. The app asks before it quits.

## Milestone 5: Integration

- **Smoke test:** passed.
- **Unit tests:** `DropRules`, `Favorites`, `ItemInfo` with sizes and cancelling, `Volume`.
- **Verified by assertion (UI tests):** Quick Look opens with Space, ⌘Y and the menu and follows the
  arrow keys; dropping files on folders in both views with and without modifier keys, spring loading,
  dropping on favorites; every entry of the context menu in both views; the Open With menu; package
  contents; tabs and windows; adding, ordering and removing favorites; ejecting a disk image; the info
  window; the settings.
- **Verified by visual review:** `Drop-files-in-both-views`, `Folders-spring-open`, `Tabs`,
  `Favorites-and-sidebar`, `Info-window` (light and dark), `Settings-take-effect`. The review led to a
  wider sidebar and to a shorter text for small sizes.
- **Unverified:** drops in the tests are simulated, because real drags need the window server and an
  unlocked screen. Therefore dragging out of the app, drags between Ammonite and Finder, promised files
  and dragging a favorite out of the sidebar need a manual check. Closing Quick Look could not be
  observed, because its animation does not end while the display sleeps. Opening files with another
  app, changing the default app, sharing, Show in Finder and Open in Terminal are only checked for being
  offered, because the tests do not start other apps.

Manual checklist:

1. Select a picture, press Space, move on with ↓ and close the panel with Space.
2. Drag a file from Ammonite to Finder and back. Hold ⌥ to copy it.
3. Drag a file onto a folder and wait. The folder opens and the file can be dropped inside of it.
4. Drag an attachment from Mail into Ammonite.
5. Drag a folder into the favorites, change the order and drag it out again.
6. Right-click a text file and choose another app under Open With.
7. Connect a USB drive. It appears in the sidebar and its button ejects it.
