#!/bin/bash
# Draws predefined states of the windows in light and dark mode into build/snapshots/<language>/.
# Neither a visible screen nor a permission is needed.
# Usage: scripts/snapshot.sh [en|de] [name filter]
set -euo pipefail
cd "$(dirname "$0")/.."

language=${1:-en}
output="build/snapshots/$language"
[[ $# -gt 1 ]] || rm -rf "$output"
mkdir -p "$output"
scripts/build.sh debug > /dev/null
tree=$(scripts/fixtures.sh create)
trap 'scripts/fixtures.sh remove "$tree"' EXIT
locale=en_US
[[ "$language" == en ]] || locale="${language}_$(tr '[:lower:]' '[:upper:]' <<< "$language")"
build/debug/Ammonite.app/Contents/MacOS/Ammonite --open "$tree" --snapshot "$output" --ui-test-filter "${2:-}" \
    -AppleLanguages "($language)" -AppleLocale "$locale"
echo "Snapshots are in $output"
