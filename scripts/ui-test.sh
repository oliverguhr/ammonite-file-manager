#!/bin/bash
# Builds the debug app and runs the UI tests on fresh fixture trees.
# Usage: scripts/ui-test.sh [name filter]
# Without a filter, several instances of the app share the tests, each with a tree of its own.
# Screenshots and the accessibility hierarchy are written to build/screenshots/.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# -gt 0 ]] || rm -rf build/screenshots
mkdir -p build/screenshots
logs=$(mktemp -d "${TMPDIR:-/tmp}/ammonite-ui-test.XXXXXX")
trees=()
cleanup() {
    for tree in "${trees[@]}"; do scripts/fixtures.sh remove "$tree"; done
    rm -r "$logs"
}
trap cleanup EXIT

# The tests change files, so they must never run outside of a fixture.
add_tree() {
    [[ "$1" == */ammonite-fixture.*/volume/tree && -d "$1" ]] || { echo "Not a fixture: '$1'" >&2; exit 1; }
    trees+=("$1")
}

scripts/fixtures.sh create > "$logs/tree" &
fixture=$!
status=0
scripts/build.sh debug || status=$?
wait "$fixture"
add_tree "$(cat "$logs/tree")"
[[ $status -eq 0 ]] || exit "$status"
parts=4
[[ $# -eq 0 ]] || parts=1
for ((index = 1; index < parts; index++)); do add_tree "$(scripts/fixtures.sh copy "${trees[0]}")"; done

pids=()
for index in "${!trees[@]}"; do
    build/debug/Ammonite.app/Contents/MacOS/Ammonite --open "${trees[$index]}" --ui-test build/screenshots \
        --ui-test-filter "${1:-}" --ui-test-part "$index/$parts" -AppleLanguages '(en)' -AppleLocale en_US \
        > "$logs/$index.log" 2>&1 &
    pids+=($!)
done
failed=0
for index in "${!pids[@]}"; do
    wait "${pids[$index]}" || failed=1
    cat "$logs/$index.log"
done
passed=$(cat "$logs"/*.log | grep -c '^✔' || true)
broken=$(cat "$logs"/*.log | grep -c '^✘' || true)
echo "Total: $passed UI tests passed, $broken failed"
exit $failed
