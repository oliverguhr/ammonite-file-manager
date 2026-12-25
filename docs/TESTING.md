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
