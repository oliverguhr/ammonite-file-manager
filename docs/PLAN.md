# Plan

Status of the milestones from [SPEC.md](../SPEC.md), section 5. Every step is one commit, made
when the build and the tests pass. `[x]` is done, `[ ]` is open.

## Milestone 1: Scaffold

- [x] 1.1 Repository: `SPEC.md`, `.gitignore`
- [x] 1.2 Plan and decision log
- [x] 1.3 `AmmoniteCore` package with a test target
- [x] 1.4 App target, bundle script, window with sidebar and path bar, main menu
- [x] 1.5 Fixture script, UI test runner, smoke test
- [x] 1.6 Repository files: README, license, contributing guide, changelog, CI, architecture

## Milestone 2: Browsing

- [x] 2.1 Core: file entries, directory reader, readable errors
- [x] 2.2 Core: sorting, filtering, hidden files, folder model with in-place expansion
- [x] 2.3 Core: navigation history, path input, completion, path bar layout
- [x] 2.4 App: list view, navigation, status bar
- [x] 2.5 App: path bar with segments, edit mode and truncation
- [x] 2.6 App: view settings per folder, columns, sorting, hidden files
- [x] 2.7 App: automatic refresh

## Milestone 3: Selection and icon view

- [x] 3.1 Core: `SelectionModel` and the shared selection test table
- [x] 3.2 App: mouse and keyboard input of the list view through `SelectionModel`
- [x] 3.3 App: icon view with thumbnails on the same input code
- [x] 3.4 Type-ahead and filter
- [x] 3.5 UI tests for every row of the selection table in both views

## Milestone 4: File operations

- [x] 4.1 Core: operation engine with staging, conflicts, cancel and per-item errors
- [x] 4.2 Core: undo and redo of operations
- [x] 4.3 App: operation queue, progress window, conflict dialog, error report
- [x] 4.4 App: menu commands, inline rename, clipboard
- [x] 4.5 UI tests for rename, copy, move, conflict, Trash and undo

## Milestone 5: Integration

- [x] 5.1 Quick Look
- [x] 5.2 Drag and drop with spring-loaded folders
- [x] 5.3 Context menu, Open With, Share
- [x] 5.4 Tabs, favorites, volumes
- [x] 5.5 Info window
- [x] 5.6 Settings window

## Milestone 6: Polish

- [x] 6.1 State restoration
- [x] 6.2 Performance with 50,000 entries and a 10 GB copy
- [x] 6.3 Error and empty states, Full Disk Access
- [x] 6.4 Accessibility and hierarchy dump, review of all keyboard shortcuts
- [x] 6.5 German localization
- [x] 6.6 Snapshot mode and visual review
- [x] 6.7 Final pass over README and documentation
