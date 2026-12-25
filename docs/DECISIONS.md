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
- **Bundle identifier.** No git remote is configured, so the identifier is
  `io.github.ammonite-app.Ammonite`, as section 7.5 prescribes for this case. It is defined in
  `App/Info.plist` only. Question: which GitHub account will own the repository?

## Project setup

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
