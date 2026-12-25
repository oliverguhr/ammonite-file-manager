#!/bin/bash
# Checks that every string in the app has a German translation with the same placeholders, and that no
# translation is left over.
set -euo pipefail
cd "$(dirname "$0")/.."

python3 - <<'PYTHON'
import glob, plistlib, re, subprocess, sys

def table(path):
    return plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", path]))

def placeholders(text):
    return sorted(re.findall(r"%(?:\d+\$)?(lld|@)", text))

used = set()
for path in glob.glob("App/Sources/*.swift"):
    used |= set(re.findall(r'\bL\(\s*"((?:[^"\\]|\\.)*)"', open(path, encoding="utf-8").read()))
strings = table("App/Resources/de.lproj/Localizable.strings")
plurals = table("App/Resources/de.lproj/Localizable.stringsdict")
english = table("App/Resources/en.lproj/Localizable.stringsdict")

errors = [f"not translated: {key}" for key in used - strings.keys() - plurals.keys()]
errors += [f"not used: {key}" for key in (strings.keys() | plurals.keys()) - used]
errors += [f"different placeholders: {key}" for key, text in strings.items() if placeholders(key) != placeholders(text)]
errors += [f"plural in one language only: {key}" for key in plurals.keys() ^ english.keys()]
info = table("App/Info.plist")
usage = {key for key in info if key.endswith("UsageDescription")}
errors += [f"Info.plist: {key}" for key in usage ^ table("App/Resources/de.lproj/InfoPlist.strings").keys()]
print("\n".join(sorted(errors)) or f"{len(used)} strings are translated")
sys.exit(bool(errors))
PYTHON
