# Specification: Ammonite, a native file manager for macOS

Working title: **Ammonite** (named after the ammonite, the extinct relative of the nautilus)

## 1. Goal

Ammonite is a single-pane file manager for macOS that feels like a native Mac app and follows the interaction model of GNOME Nautilus. It should be able to replace Finder in the daily work of a developer. Two properties are the reason this project exists, and they take priority over everything else:

1. The path of the current folder is visible at all times and can be edited directly.
2. Selection with mouse and keyboard behaves identically in every view.

The project is open source and is developed in a repository that can be published on GitHub at any time without further cleanup (see section 7). It is not distributed through the Mac App Store.

## 2. Non-goals for the first version

The following items are deliberately out of scope and should not be prepared for either:

- A dual-pane, commander-style layout
- SFTP, FTP, S3 and other remote protocols (volumes mounted by the system work anyway)
- Replacing the desktop or disabling Finder
- Finder Sync extensions and badges from cloud services
- Column view (Miller columns)
- System-wide Spotlight search (a filter within the current folder is enough)
- Editing tags and comments
- Sandboxing, notarization and App Store compliance

## 3. Technical constraints

- **Language and frameworks:** Swift and AppKit. The file views are built with NSTableView or NSOutlineView and NSCollectionView, because only these deliver native behavior for large folders, keyboard handling, drag and drop, and context menus. SwiftUI is allowed for the settings window and simple dialogs.
- **Target system:** The macOS version installed on the development machine, at least macOS 26. Check the installed Xcode and macOS versions first and set the deployment target accordingly.
- **Project setup:** The Xcode project is not written by hand but generated from a description (XcodeGen with `project.yml` if available, otherwise a Swift package with a script that builds the app bundle). The build must run entirely from the command line.
- **Layers:** All logic without UI dependencies lives in a separate Swift package `AmmoniteCore` with unit tests. This includes the directory model, sorting, the selection model, navigation history and file operations. The app itself contains only views and controllers.
- **Permissions:** The app runs without a sandbox and is signed ad hoc locally. When macOS denies access to a protected folder, the app shows an understandable message that points to Full Disk Access and does not crash.
- **Concurrency:** Reading folders and all file operations run off the main thread. The interface must not block, even for folders with 50,000 entries or on slow network volumes.
- **Dependencies:** As few external packages as possible. Every exception is justified in `docs/DECISIONS.md` and must have a license compatible with the project license.

## 4. Functional requirements

### 4.1 Windows and navigation

- A window consists of a sidebar, toolbar, path bar, file view and status bar.
- The sidebar shows favorites (editable by drag and drop), the user's standard folders and all mounted volumes with an eject button.
- There are native window tabs (⌘T, ⌘W) and multiple windows (⌘N).
- Navigation covers back and forward (⌘[ and ⌘]), up one level (⌘↑), open (⌘↓ and double-click) and jumping to the home folder (⇧⌘H).
- The status bar shows the number of items, the number and total size of the selection, and the free space on the volume.
- Window position, tabs, last opened folders and view settings are restored on the next launch.

### 4.2 Path bar (core requirement)

- The path bar is always visible and cannot be hidden.
- In its normal state it shows the full path as clickable segments. Clicking a segment navigates there; right-clicking offers "Copy Path" and "Open in Terminal".
- ⌘L or a click on the empty area turns it into a text field containing the POSIX path. The text field supports the tilde, completion with the Tab key and pasting paths from the clipboard. Return navigates, Escape cancels.
- An invalid path is marked in the field and does not open a dialog.
- When the path is too long for the window width, the middle segments are truncated and the current folder always stays readable.

### 4.3 Views

- **List view:** Columns for name, date modified, size and kind that can be sorted, reordered, shown and hidden. Folders can be expanded in place.
- **Icon view:** A grid with adjustable icon size and thumbnails from QLThumbnailGenerator.
- ⌘1 and ⌘2 switch between the views. View and sort order are remembered per folder, with a configurable default.
- Sorting: The "folders first" option is on by default. Names are sorted the way Finder sorts them (`localizedStandardCompare`).
- Hidden files can be toggled with ⇧⌘. (Shift-Command-Period).
- Typing in the file view jumps to the first matching entry (type-ahead). ⌘F opens a filter that narrows the entries of the current folder.
- The view refreshes automatically when the folder changes on disk (FSEvents or DispatchSource) and keeps selection and scroll position.
- Packages (for example `.app`) are treated as files; their contents are reachable through the context menu.

### 4.4 Selection (core requirement)

Selection is determined by a single, view-independent `SelectionModel` in `AmmoniteCore`. Both views forward mouse and keyboard events to this model and only render its state. The reference is always the currently visible order of entries, which in icon view means reading order, row by row from left to right.

| Input | Behavior in every view |
|---|---|
| Click | Selects exactly this entry and sets the anchor to it. |
| ⌘-click | Toggles the selection of this entry and sets the anchor to it. |
| ⇧-click | Selects the contiguous range from the anchor to the clicked entry and replaces the previous selection. The anchor does not change. |
| ⇧⌘-click | Adds the range from the anchor to the clicked entry to the existing selection. |
| Arrow keys | Move the selection by one entry and reset the anchor. |
| ⇧ with arrow keys | Extend or shrink the range starting from the anchor. |
| ⌘A | Selects all entries. |
| Click on empty space, Escape | Clears the selection. |
| Dragging a rectangle | Selects all entries it touches, with ⌘ in addition to the existing selection. |

A ⇧-click without an existing anchor behaves like a plain click. A click on an entry in a background window brings the window to the front and also selects the entry. This table is covered completely by unit tests that use the same test cases for both views.

### 4.5 File operations

- New folder (⇧⌘N), rename, duplicate (⌘D), copy, move, move to Trash (⌘⌫), make alias and compress.
- Return renames, as is customary on the Mac. A setting switches this so that Return opens and F2 renames.
- Clipboard: ⌘C copies, ⌘X marks for moving (the entries are shown dimmed), ⌘V pastes and ⌥⌘V moves as in Finder. The clipboard is compatible with Finder.
- Copying and moving run through a queue with progress display, remaining time and cancel. On APFS, files are cloned when source and destination are on the same volume (`copyfile` with `COPYFILE_CLONE`).
- On name conflicts a dialog asks whether to replace, skip or keep both, with the option to apply the decision to all further conflicts.
- Rename, move, copy and move to Trash can be undone with ⌘Z.
- The app never deletes permanently. The first version has no "Delete Immediately" command and does not empty the Trash.
- Errors (missing permissions, full disk, vanished source) are reported understandably per operation without aborting the remaining operations.

### 4.6 System integration

- Space opens Quick Look (QLPreviewPanel) for the selection, and the arrow keys step through it.
- Drag and drop works within the app and with all other apps in both directions. ⌥ copies, ⌘ moves, dropping onto folders and sidebar entries is supported, and folders spring open on hover.
- The context menu contains Open, Open With (including changing the default app), Get Info, Rename, Duplicate, Compress, Cut, Copy, Copy Path, Open in Terminal, Show in Finder, Share and Move to Trash.
- "Get Info" shows kind, size (computed asynchronously for folders), dates, permissions and path in a separate window.
- The app supports light and dark mode, the system accent color, VoiceOver labels and complete operation through the menu bar.
- The app icon shows an ammonite shell on a folder. A script in the repository draws it, so that it can be changed without a graphics program.

### 4.7 Language

- The development language is English. All user-facing strings are localized, with English as the base language and German as a complete second localization.

## 5. Milestones

Every milestone ends with a working build, green tests and a commit.

1. **Scaffold:** Project, command-line build, `AmmoniteCore` with a test target, an empty window with sidebar and path bar, and the repository files from section 7.
2. **Browsing:** List view, navigation, history, path bar with edit mode, sorting, hidden files, automatic refresh.
3. **Selection and icon view:** `SelectionModel` with tests, icon view with thumbnails, keyboard navigation and type-ahead.
4. **File operations:** The operations from section 4.5 with queue, conflict dialog, undo and clipboard.
5. **Integration:** Quick Look, drag and drop, context menu, tabs, favorites and volumes, info window, settings.
6. **Polish:** State restoration, performance with large folders, error cases, accessibility, a review of all keyboard shortcuts, and a final pass over the README and the documentation.

## 6. Working method

- Before anything else, initialize a git repository in the project folder if there is none (default branch `main`), add the `.gitignore` and make `SPEC.md` the first commit.
- Commit continuously while developing: every completed step from `docs/PLAN.md` is its own commit, made as soon as the build and the tests pass, together with the tests and documentation that belong to it. Do not collect a whole milestone in one commit, and never leave finished work uncommitted.
- At the end of every milestone the working tree is clean and the commit is tagged `milestone-1` to `milestone-6`, so that each stage can be checked out later.
- Do not rewrite history (no amend of earlier commits, no rebase, no force), and do not push or create a remote; publishing is done by the owner.
- Then create `docs/PLAN.md`, which breaks the milestones down into concrete steps, and keep its status current.
- Create `CLAUDE.md` with the commands for build, test and run and the most important architecture rules.
- Make open detail decisions yourself. Follow the Human Interface Guidelines and Finder's behavior first, and record every decision with one sentence of reasoning in `docs/DECISIONS.md`. The work is meant to run unattended from start to finish, so do not stop to ask questions: when something is unclear or would contradict sections 1 to 4, choose the option closest to the specification, mark it as an open question in `docs/DECISIONS.md` and continue.
- After every milestone, launch the built app from the command line and confirm that it starts, opens a window and keeps running for ten seconds without crashing. Record the result in `docs/TESTING.md`.
- Never mark a milestone as done in `docs/PLAN.md` while the build or the tests fail. Everything that could not be verified automatically is listed in `docs/TESTING.md` as requiring manual verification, not reported as working.
- Write unit tests for the logic in `AmmoniteCore` before or while implementing it. The interface is verified as described in section 6.1.
- At the end of every milestone, write a short manual checklist in `docs/TESTING.md` that lets a person verify the behavior by hand in a few minutes.
- Everything in the repository is written in English: identifiers, comments, commit messages and all documentation.

### 6.1 Verifying the interface

The interface is verified by the agent itself, by automated UI tests that assert behavior and by inspecting screenshots that these tests and the app produce. Neither replaces the other.

- **Fixture folder:** A script creates a deterministic test tree in a fresh temporary directory (nested folders, files of several kinds, hidden files, long names, a folder with 50,000 entries). The app accepts a launch argument that opens a window on a given folder and skips state restoration. All interface testing happens inside this tree and never in real user folders.
- **Accessibility identifiers:** Every control and every file entry has a stable accessibility identifier, so that tests can address them without relying on coordinates.
- **UI tests (XCUITest):** A UI test target drives the real app on the fixture folder and asserts behavior. It covers at least the path bar (always visible, ⌘L edit mode, navigation by segment, invalid path), every row of the selection table in list view and in icon view with identical expectations, navigation and history, rename, copy and move with a conflict, move to Trash and undo, Quick Look, tabs, and the menu bar reaching every action. UI tests save a screenshot at each significant step as a test attachment.
- **Screenshots from UI tests:** The UI tests capture the app window with the XCUITest screenshot API at every significant step and in both appearances (light and dark). A script exports these images from the test result bundle into `build/screenshots/` (ignored by git), named after test and step.
- **Snapshot mode:** In debug builds the app accepts a launch argument that renders a list of predefined window states (each view, edit mode of the path bar, selection states, conflict dialog, info window, settings) off screen to PNG files and then quits. This needs no screen permissions and serves as a fallback when UI tests cannot capture the screen.
- **Hierarchy dump:** A test writes the accessibility hierarchy of the main window to a text file, so that structure, labels and identifiers can be checked without an image.
- **Visual review:** After every milestone, open the exported images with the file reading tool and inspect them yourself. Check what assertions cannot: layout and alignment, truncation of long paths and names, light and dark mode, focus rings, selection highlight, empty and error states, and whether anything looks unlike a native Mac app. To investigate something specific, write a short exploratory UI test that performs the interaction and captures the result, look at the image, fix the problem and run it again. Screen control (computer use) is not available in this environment and is not required.
- **Interactions:** Drag and drop within the app and between the app and Finder, spring-loaded folders and scrolling a large folder are exercised through XCUITest gestures (press, drag and drop between elements, also across applications) with a screenshot before and after.
- **Evidence:** Record for each milestone in `docs/TESTING.md` what was verified by assertion, what by visual review of which screenshots and what remains unverified. If the UI test runner is blocked by a missing permission or a system dialog, say so there, fall back to snapshot mode and continue; do not report unverified behavior as working.

## 7. Repository and publication

The repository must be publishable on GitHub at any commit on the main branch. A stranger should be able to understand what the project is, build it and contribute without asking questions.

### 7.1 Layout

```
README.md            Project overview (see 7.2)
SPEC.md              This specification
LICENSE              Project license
CONTRIBUTING.md      How to build, test and submit changes
CHANGELOG.md         Notable changes per version (Keep a Changelog format)
CLAUDE.md            Instructions for coding agents
.gitignore           Xcode, Swift Package Manager and macOS artifacts
.github/             CI workflow, issue and pull request templates
docs/                PLAN.md, DECISIONS.md, TESTING.md, ARCHITECTURE.md
```

### 7.2 README

The README is kept current with every milestone and contains:

- The app icon as a logo
- One paragraph on what Ammonite is and why it exists (the two core properties from section 1)
- The current status, stated honestly (which milestones are done, what does not work yet)
- A feature list and a table of the keyboard shortcuts
- Requirements, build and run instructions that work from a fresh clone
- A section on permissions that explains Full Disk Access and why the app is not sandboxed
- A note that builds are signed ad hoc, so users build from source or have to approve the app in Gatekeeper
- Scope and non-goals, with a link to this specification
- The license
- Screenshots of the list view and the icon view that show demo files only, never the name or the files of a real user

### 7.3 License

- The project is licensed under the MIT License. The copyright holder is taken from the git configuration (`user.name`).
- Source files do not carry license headers; the `LICENSE` file is sufficient.

### 7.4 Continuous integration

- A GitHub Actions workflow builds the app and runs the `AmmoniteCore` tests on every push and pull request, on a macOS runner whose Xcode supports the deployment target.
- The workflow uses the same commands that are documented in the README and in `CLAUDE.md`.
- The UI test target runs locally. It is part of CI only if it proves stable on the hosted runner; otherwise the README states that UI tests are run locally before a release.

### 7.5 Hygiene

- No absolute paths, user names, host names or other details of the development machine appear in code, tests, documentation or fixtures.
- No secrets, signing identities, provisioning profiles or team identifiers are committed. Signing settings are ad hoc and work on any machine.
- The bundle identifier is defined in exactly one place. Use `io.github.<owner>.Ammonite`, with the owner taken from the git remote; if no remote is configured yet, use `io.github.ammonite-app.Ammonite` and note it as an open question in `docs/DECISIONS.md`.
- Commits are small, self-contained and have descriptive messages, so that the history is readable for outsiders.
- Versioning follows Semantic Versioning and starts at 0.1.0. The version is defined in one place and reflected in `CHANGELOG.md`.

## 8. Safety rules for development

- Tests and manual experiments with file operations work exclusively in freshly created temporary directories. Tests never modify real user folders.
- No code calls `removeItem` on user paths. Removing always means `trashItem`.
- Operations that would overwrite files do so only after an explicit decision in the conflict dialog.

## 9. Acceptance criteria

- The app launches, and the path is visible in every state and editable with ⌘L.
- All cases of the selection table behave the same in list and icon view and are covered by tests.
- A folder with 50,000 files opens in under two seconds and scrolls smoothly.
- Copying 10 GB shows progress, can be cancelled and leaves no partial files behind after cancelling.
- Every action from section 4 is reachable through the menu bar and the keyboard.
- The UI test target passes locally, and `docs/TESTING.md` documents the visual review of the final build, including list and icon view in light and dark mode.
- A fresh clone builds and passes the tests with the documented commands, locally and in CI.
- The README, `CHANGELOG.md` and the files in `docs/` reflect the state of the latest commit.
