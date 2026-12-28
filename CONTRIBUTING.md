# Contributing

Thank you for considering a contribution. Please open an issue before starting on a larger change,
and check the non-goals in section 2 of the [specification](SPEC.md) first.

## Build and test

You need macOS 27 and Swift 6.2 or later (Xcode 27 or the Command Line Tools).

```sh
scripts/build.sh                          # release build in build/Ammonite.app
swift test --package-path AmmoniteCore    # unit tests
scripts/ui-test.sh                        # UI tests, about a minute
scripts/ui-test.sh Selection              # only the UI tests whose name contains "Selection"
scripts/ui-test.sh "Copying 10 GB"        # writes 20 GB to the disk, therefore only on request
scripts/snapshot.sh en                    # draws all important states, also with "de"
scripts/check-localization.sh             # finds missing German translations
scripts/smoke-test.sh                     # launches the built app for ten seconds
swift scripts/draw-icon.swift             # draws the app icon again after changing the script
```

The UI tests open windows of the app on your screen. They work on a temporary disk image and never
touch your own files. Screenshots of every step are written to `build/screenshots/`.

## Rules

- Logic without UI dependencies belongs in `AmmoniteCore` and needs unit tests.
- Tests work in temporary directories only and never in real user folders.
- Nothing is deleted permanently. Removing a user's file always means moving it to the Trash.
- Every user-facing string goes through `L("…")` and needs a German translation in
  `App/Resources/de.lproj`.
- Every control has an accessibility label and a stable accessibility identifier (`NSControl.describe`).
- Identifiers, comments, commit messages and documentation are written in English.
- Record design decisions with one sentence of reasoning in [docs/DECISIONS.md](docs/DECISIONS.md).

## Submitting changes

Keep commits small and self-contained, describe the reason for the change in the message, and add an
entry to the "Unreleased" section of [CHANGELOG.md](CHANGELOG.md). Pull requests need a green CI run
and a note on whether the UI tests pass locally.
