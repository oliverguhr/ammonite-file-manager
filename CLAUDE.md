# Instructions for coding agents

Read [SPEC.md](SPEC.md) for what to build and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the
code is organized. Status: [docs/PLAN.md](docs/PLAN.md).

## Commands

```sh
scripts/build.sh                          # release build in build/Ammonite.app
scripts/build.sh debug                    # debug build in build/debug/Ammonite.app
open build/Ammonite.app                   # run
swift test --package-path AmmoniteCore    # unit tests
scripts/ui-test.sh [name filter]          # UI tests, screenshots in build/screenshots/
scripts/snapshot.sh [en|de]               # draw predefined states into build/snapshots/
scripts/check-localization.sh             # find missing German translations
scripts/smoke-test.sh                     # launch the built app for ten seconds
swift scripts/draw-icon.swift             # draw the app icon again after changing the script
```

Xcode is not required. The UI tests are not XCUITests, see docs/DECISIONS.md.

## Rules

- `AmmoniteCore` has no UI dependencies and contains all logic; `App` contains views and controllers.
- `SelectionModel` is the only place that decides what is selected. Both file views forward input to
  it and render its state.
- Folders are read and files are changed off the main thread.
- Never call `removeItem` on a user's path. Removing means `trashItem`. The only exception is the
  app's own staging folder.
- Overwriting needs an explicit decision in the conflict dialog.
- Tests and experiments with file operations only run in temporary directories, never in the home
  folder. `scripts/fixtures.sh` creates a tree on a temporary disk image.
- Every user-facing string goes through `L("…")` with a German translation.
- Every control and file entry has a stable accessibility identifier.
- The bundle identifier and the version are defined only in `App/Info.plist`.
- Everything in the repository is written in English. No absolute paths, user names or host names.
- One commit per step in docs/PLAN.md, with green build and tests. Do not rewrite history or push.
- Record decisions in docs/DECISIONS.md and what was verified in docs/TESTING.md.
