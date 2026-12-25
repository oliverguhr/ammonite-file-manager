#!/bin/bash
# Builds the debug app and runs the UI tests on a fresh fixture tree.
# Usage: scripts/ui-test.sh [name filter]
# Screenshots and the accessibility hierarchy are written to build/screenshots/.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build.sh debug
tree=$(scripts/fixtures.sh create)
trap 'scripts/fixtures.sh remove "$tree"' EXIT

[[ $# -gt 0 ]] || rm -rf build/screenshots
mkdir -p build/screenshots
build/Ammonite.app/Contents/MacOS/Ammonite --open "$tree" --ui-test build/screenshots \
    --ui-test-filter "${1:-}" -AppleLanguages '(en)' -AppleLocale en_US
