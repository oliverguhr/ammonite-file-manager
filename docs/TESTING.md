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

## Milestone 6: Polish

- **Smoke test:** passed. In addition, the release build was started with a prepared session of two
  windows, one of them with two tabs. It restored both and saved them again.
- **Unit tests:** 69 tests in 16 suites.
- **Verified by assertion (UI tests):** 45 tests, among them: windows, tabs, frames and folders are
  restored; 50,000 entries open and scroll in both views; Tab and Return in the sidebar; every command is
  in the menu bar with its shortcut, and no shortcut is used twice, with and without tabs; every control
  that the app creates has a label and an identifier in the accessibility hierarchy. The hierarchy and the
  list of shortcuts are written to `build/screenshots/*.txt`.
- **On request:** `scripts/ui-test.sh "Copying 10 GB"` copies between two volumes, cancels after a third,
  checks that neither a file nor used space is left, and then copies everything.
- **Fresh clone:** `scripts/build.sh`, the unit tests and the UI tests passed in a new clone.
- **Verified by visual review:** all snapshots from `scripts/snapshot.sh` in English and a selection in
  German, plus the screenshots of the UI tests. The review of this milestone led to these changes: the
  hint below the favorites was cut off in German and too pale in dark mode, and the titles of file
  operations were grammatically wrong in German for several items.
- **Found by the new tests:** ⌘N opened a tab instead of a window; VoiceOver did not get the labels of
  text fields and buttons, because macOS asks their cells.
- **Unverified:** how VoiceOver reads the app; the translucent materials of sidebar and toolbar, which
  cannot be drawn without a screen; the contents of the Quick Look panel, which another process draws; the
  permission dialogs of macOS and the way through Full Disk Access.

Manual checklist:

1. Open two windows, one with several tabs, quit with ⌘Q and start the app again. Everything is back.
2. Turn on VoiceOver with ⌘F5 and move through the sidebar, the path bar and the files.
3. Open `~/.Trash` with ⌘L. Without Full Disk Access the app explains what to do.
4. Set the system language to German and look through the menus.
5. Scroll a folder with many thousands of files with the trackpad.

## After milestone 6

- **Cut in the context menu:** the UI test `Context menu acts on the clicked entry` cuts a file in both
  views and checks that it is marked for moving and dimmed.
- **First click in a background window:** the icon view ignored it, and so did icons and free areas in the
  list. The UI test `A click in a background window selects` checks the whole area of an entry.
- **Every UI test starts with the default view settings,** because `Settings take effect` failed after a
  test that had changed the icon size of the same folder.
- **App icon:** reviewed as macOS renders it for the built app, from 380 down to 16 points on light and
  dark. Images of its own for 16 and 32 pixels ended up on a gray tile, so macOS scales these sizes.
  How the icon looks in the Dock and in the About window still needs a look by a person.
- **Keyboard tests while the Mac is in use:** up to seven UI tests failed, not always the same ones, when
  other windows competed for the focus. The app was active without a key window, and key events were lost.
  `TestApplication` now passes them on in this case too. After that, one complete run passed all 46 tests,
  and in the other only the drawing time for 50,000 files was too long (33 ms instead of 16 ms) while
  other programs kept the machine busy. On its own that test passed three times.
- **Runs of the first three changes:** 69 unit tests passed. The UI tests ran twice: 46 passed, and 45 of 46 in the other run, where
  opening 50,000 files as icons took 5.0 s once. Four more runs of that test took 0.8 s, the same as
  without these changes.

## Acceptance criteria

The criteria from section 9 of the [specification](../SPEC.md), checked with the final build.

| Criterion | Result | Evidence |
|---|---|---|
| The app launches, and the path is visible in every state and editable with ⌘L. | Verified | `scripts/smoke-test.sh`; UI tests `Window shows sidebar and path bar`, `Path bar edit mode`, `Path bar marks invalid paths`, `Long paths are truncated in the middle`; the path bar is visible in every snapshot and has no command to hide it |
| All cases of the selection table behave the same in list and icon view and are covered by tests. | Verified | `SelectionModelTests` with the same cases for a list and a grid; UI tests `Selection table in list view` and `Selection table in icon view` with the same 18 cases |
| A folder with 50,000 files opens in under two seconds and scrolls smoothly. | Verified, feel needs a manual check | UI test `50,000 entries open and scroll quickly` on the debug build: opened in 0.8 to 1.3 s, 95 % of the frames took less than 12 ms to lay out and draw. How smooth it looks on a screen needs a person. |
| Copying 10 GB shows progress, can be cancelled and leaves no partial files behind after cancelling. | Verified | UI test `Copying 10 GB` between two disk images; `VolumeTests` for cancelling halfway |
| Every action from section 4 is reachable through the menu bar and the keyboard. | Verified | UI tests `Menu bar reaches every action`, `Sidebar works with the keyboard` and `Context menu acts on the clicked entry`; exceptions are listed in [DECISIONS.md](DECISIONS.md) |
| The UI test target passes locally, and this file documents the visual review of the final build, including list and icon view in light and dark mode. | Verified, with a deviation | `scripts/ui-test.sh`: 45 passed, 0 failed. The tests are not XCUITests, because Xcode is not available. Review: snapshots `List`, `Icons`, `Selection in the list`, `Path bar in edit mode`, `Path bar with an invalid path`, `Conflict dialog`, `Settings` and `Progress` in light and dark mode |
| A fresh clone builds and passes the tests with the documented commands, locally and in CI. | Locally verified, **CI requires manual verification** | Built and tested in a new clone. The workflow has never run, because the repository has no remote yet. |
| The README, `CHANGELOG.md` and the files in `docs/` reflect the state of the latest commit. | Verified | Reviewed in the last step of milestone 6 |

## Open items that need a person

- **Everything that involves other apps:** dragging to and from Finder, promised files, the clipboard
  together with Finder, Open With, changing the default app, Share, Show in Finder and Open in Terminal.
- **The first run of the CI workflow** after the repository has been published.
- **Network volumes and volumes without a Trash.**
- The manual checklists of all milestones above.
