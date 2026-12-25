#!/bin/bash
# Builds build/Ammonite.app, or build/debug/Ammonite.app for the UI tests.
# Usage: scripts/build.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=${1:-release}
swift build --configuration "$configuration"
binary="$(swift build --configuration "$configuration" --show-bin-path)/Ammonite"

app=build/Ammonite.app
[[ "$configuration" == release ]] || app="build/$configuration/Ammonite.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$binary" "$app/Contents/MacOS/Ammonite"
cp App/Info.plist "$app/Contents/Info.plist"
cp -R App/Resources "$app/Contents/Resources"
codesign --force --sign - "$app"
echo "Built $app ($configuration)"
