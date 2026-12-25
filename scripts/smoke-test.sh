#!/bin/bash
# Launches the built app on a temporary folder and checks that it opens a window and keeps running
# for ten seconds.
set -euo pipefail
cd "$(dirname "$0")/.."

folder=$(mktemp -d "${TMPDIR:-/tmp}/ammonite-smoke.XXXXXX")
log="$folder/log"
build/Ammonite.app/Contents/MacOS/Ammonite --open "$folder" 2> "$log" &
pid=$!
trap 'kill $pid 2>/dev/null || true; wait $pid 2>/dev/null || true; rm -f "$log"; rmdir "$folder"' EXIT

for _ in $(seq 10); do
    sleep 1
    kill -0 "$pid" 2>/dev/null || { echo "FAILED: the app quit early"; cat "$log"; exit 1; }
done
grep -q "Ammonite: window opened" "$log" || { echo "FAILED: no window was opened"; cat "$log"; exit 1; }
echo "PASSED: the app opened a window and ran for ten seconds"
