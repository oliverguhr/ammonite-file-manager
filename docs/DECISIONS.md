# Decisions

Every decision that the [specification](../SPEC.md) left open, with one sentence of reasoning.
Entries marked **Open question** deviate from the specification or need an answer from the owner.

## Open questions

- **UI tests do not use XCUITest.** The development machine has only the Command Line Tools, and
  XCTest, XCUITest and `xcodebuild` ship exclusively with Xcode. The UI tests therefore run inside
  the debug build of the app (`App/UITests`), drive it with real `NSEvent`s through the normal event
  queue and capture its windows with ScreenCaptureKit, which needs no permission for own windows.
  They cannot cover anything that involves another process, such as dragging to Finder; those cases
  are listed as manual checks in [TESTING.md](TESTING.md). Question: should the tests be ported to
  XCUITest once Xcode is available?

## Project setup

- **The bundle identifier `io.github.ammonite-app.Ammonite` does not name the repository owner**, so that it
  can stay the same if the project moves to another account.
- **The git repository uses SHA-256**, the format chosen when it was created on GitHub. The CI workflow needs
  `actions/checkout` 6.0.3 or newer for it.
- **Swift package with a bundle script instead of XcodeGen**, because XcodeGen needs Xcode and is
  not installed; `scripts/build.sh` builds the executable and assembles the signed app bundle.
- **Deployment target macOS 27.0**, the version of the development machine; GitHub offers a hosted
  runner with macOS 27 under the label `xcode-27`.
- **Swift Testing instead of XCTest** for the unit tests, because it is part of the Command Line
  Tools and works the same with Xcode.
- **No external packages.** Nothing in the specification needs one.
- **AppKit everywhere, no SwiftUI**, because the settings window is a handful of controls and a
  second UI framework would not make it shorter.
- **Plain `.strings` files** instead of a string catalog, because catalogs are compiled by a tool
  that only ships with Xcode.

## Browsing

- **Names are shown as they are on disk**, without localized folder names and with all extensions,
  because the path bar shows real paths and both have to match. Only the sidebar uses the localized
  names of the standard folders, as Finder does.
- **Tab in the path bar completes folder names only**, first to the longest unambiguous text and then
  through the candidates, because the bar leads to folders; a path to a file still works and selects
  the file in its folder.
- **The arrow keys left and right expand and collapse folders in the list**, as in Finder, because
  the list has no horizontal order to move in.
- **Going up selects the folder one came from**, as in Finder.
- **Size and free space use decimal units**, as in Finder.
- **The filter applies to the shown folder, not to folders expanded in place**, because the
  specification calls it a filter for the current folder.
- **"Folders first" and hidden files apply to the whole app**, view and sort order to one folder,
  because the specification lists only view and sort order as remembered per folder.
- **macOS adapts shortcuts such as ⌘[ to the keyboard layout.** This is the system default and the
  behavior of Finder; on a German keyboard, for example, a bracket cannot be typed with ⌘ alone.
- **The toolbar cannot be hidden**, so that the filter field always has a place.

## Selection and views

- **In the icon view, ↑ and ↓ move by one row** and ← and → by one entry, because a grid is read row by
  row; ⇧ extends the range in reading order in both cases, so that a range is always contiguous.
- **⇧ with an arrow key replaces the selection with the range from the anchor**, exactly like a
  ⇧-click, because the specification defines both through the same range.
- **⇧⌘-click without an anchor behaves like a ⌘-click**, because it must not drop a selection.
- **After drawing a rectangle the anchor is the first and the moving end the last touched entry**, so
  that ⇧ continues naturally.
- **A click on one of several selected entries takes effect when the button is released**, so that all
  of them can be dragged; this is what Finder does.
- **In the list, a drag that starts on icon or name moves the entry, any other drag draws a
  rectangle**, as in Finder.
- **Folders expanded in the list are not shown in the icon view**, because a grid has no hierarchy.
- **Type-ahead only matches the beginning of names** and starts over after one second.
- **The delegate of the collection view is a separate object**, because `NSCollectionView` forwards
  `willDisplayItem` to its delegate and loops forever when it is its own delegate.

## File operations

- **Copies are made in a staging folder on the destination volume** (`.itemReplacementDirectory`, or a
  hidden folder next to the destination on volumes without one) and moved to their place when they are
  complete, because a cancelled copy must not leave partial files behind.
- **Items are put in place with an exclusive rename**, because checking for an existing file first
  leaves a gap in which another program can create one.
- **Replace moves the existing item to the Trash** instead of overwriting it, because the app never
  deletes anything and undo can bring it back.
- **Replace works on whole folders**; there is no merging, as in Finder's default.
- **Moving to another volume copies first and then moves the original to the Trash.** The original stays
  when any part of it could not be copied.
- **Copying an item into its own folder creates a second one**; moving it there does nothing.
- **Copies keep permissions, dates, extended attributes, access control lists and the Finder lock.**
  These are applied after the copy is in place, because a locked item cannot be moved.
- **Transfers run one after the other, short operations have a queue of their own**, so that renaming a
  file does not wait for a long copy.
- **Compressing uses `/usr/bin/ditto`**, the tool that creates archives the way Finder does.
- **Undoing a copy moves the copies to the Trash**, because they may have been changed since.
- **There is one undo history for all windows**, because an operation often involves two of them. Text
  fields have a separate one, so that ⌘Z in a text never moves files.
- **Keep Both is the default in the conflict dialog**, because pressing Return by accident must not
  replace anything.
- **Cut files are marked only inside the app**, because the clipboard has no standard for it; pasting
  them in Finder copies them.
- **The progress window appears after half a second**, so that it does not flicker for quick operations.
- **Files count in the progress with their size plus 100 kB**, because creating a file takes time even
  when it is empty.
- **Quitting during an operation asks first**, then cancels it and waits until nothing is left behind.
- **F2 always renames**, independent of the setting for the Return key.
- **Make Alias has the shortcut ⌃⌘A**, as in Finder; Compress and Rename have none in the menu, also as
  in Finder.

## Integration

- **Space continues a name that is being typed and otherwise opens Quick Look**, as in Finder.
- **With several selected items the arrow keys step through them inside of Quick Look**; with a single
  one they move the selection, so that a whole folder can be viewed.
- **Dropped files move within a volume and are copied to another one**, as in Finder; ⌥ and ⌘ override
  this.
- **Files promised by other apps are received in a staging folder and then copied into place**, because
  the other app would overwrite existing files without asking.
- **Folders spring open after the delay from System Settings** (`com.apple.springing.delay`).
- **⌘T opens the current folder in a new tab**, because a second view on the same place is the usual
  reason for a tab. ⌘N opens the home folder.
- **⌥⌘C copies the path** of the selection or, when nothing is selected, of the folder, one per line.
- **Favorites are separate from the standard folders** and start out empty, because the standard folders
  are always listed.
- **Favorites are stored by path.** A renamed folder has to be added again.
- **The info window is read-only.** The specification asks for showing the details.
- **Get Info on several items shows their total size** in one window instead of opening many.
- **⌘R shows the selection in Finder**, because Finder uses this shortcut for showing an item in its
  enclosing folder.

## Polish

- **The app saves its session itself** instead of using the window restoration of macOS, because that is
  switched off by default in System Settings and the specification asks for it unconditionally.
- **A restored folder that no longer exists shows the usual explanation**, because looking for a
  replacement at launch could block on a network volume that is not reachable.
- **`--open` neither restores nor saves the session**, so that tests leave no traces.
- **⌘. cancels all running file operations**, because the progress window never takes the keyboard focus.
- **Return in the sidebar opens the selected folder**, and Tab leads from the files to the sidebar.
- **Arranging columns and favorites needs the mouse**, as in Finder. Everything else that section 4 of the
  specification calls an action has a menu command or a key.
- **The back, forward and view buttons in the toolbar have labels but no accessibility identifiers**,
  because macOS creates them and offers no way to set one.
- **German uses the informal address (du)**, as macOS does.
- **`scripts/draw-icon.swift` draws the icon, and the result is in the repository**, because the shell is a
  spiral that code describes exactly, and building the app must not depend on drawing it.
- **The app drew the screenshots in the README itself**, with the same code as `scripts/snapshot.sh` and a
  demo volume with made-up files. The sidebar is therefore plain instead of translucent, and the window
  corners and the shadow were added afterwards.
- **The icon is a plain `.icns` file without a dark or tinted variant**, because the tool for the layered
  format only ships with Xcode.

## Tests

- **`scripts/check-localization.sh` compares the strings in the code with the translation** and runs in CI,
  because a missing translation is otherwise only visible in the German app.
- **Snapshots are drawn by AppKit with plain backgrounds instead of the translucent materials**, because
  these need a screen.
- **The copy of 10 GB is tested only on request** (`scripts/ui-test.sh "Copying 10 GB"`), because it writes
  20 GB to the disk.
- **The UI tests refuse to run outside of a disk image made by `scripts/fixtures.sh`**, both in the
  script and in the app, because they change and trash files next to the opened folder.
- **Four instances of the app share the UI tests**, each with its own clone of the disk image, which
  takes a third of the time.
