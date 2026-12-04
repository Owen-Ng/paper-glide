#!/bin/sh
# shellcheck shell=sh
# Confirms a Release PaperGlide.app has no debug or test launch hooks and
# carries the shipping version and encryption flag. Pass the .app bundle.
set -eu

app=${1:?usage: check-release-binary.sh PaperGlide.app}
binary="$app/PaperGlide"
plist="$app/Info.plist"
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)

if [ ! -f "$binary" ] || [ ! -f "$plist" ]; then
    echo "Release app is missing a binary or Info.plist: $app" >&2
    exit 1
fi

hooks=$(find "$root/App" -name '*.swift' -print0 | xargs -0 grep -hEo -- '-paperGlide[A-Za-z0-9]+' | sort -u || true)
if [ -z "$hooks" ]; then
    echo "No -paperGlide launch arguments were found in App sources." >&2
    exit 1
fi

strings_file=$(mktemp)
trap 'rm -f "$strings_file"' EXIT
strings -a "$binary" > "$strings_file"

found=""
for hook in $hooks; do
    if grep -F -q -- "$hook" "$strings_file"; then
        found="${found}${hook}
"
    fi
done
if [ -n "$found" ]; then
    echo "Release binary contains a debug or test launch hook:" >&2
    printf '%s' "$found" >&2
    exit 1
fi

echo "Checked launch arguments:"
printf '%s\n' "$hooks"

python3 - "$plist" <<'PY'
import plistlib
import sys
with open(sys.argv[1], "rb") as handle:
    info = plistlib.load(handle)
encryption = info.get("ITSAppUsesNonExemptEncryption")
short = info.get("CFBundleShortVersionString")
build = str(info.get("CFBundleVersion"))
if encryption is not False:
    sys.exit(f"ITSAppUsesNonExemptEncryption is {encryption!r}, expected false")
if short != "1.0":
    sys.exit(f"CFBundleShortVersionString is {short!r}, expected 1.0")
if build != "1":
    sys.exit(f"CFBundleVersion is {build!r}, expected 1")
print(f"Release binary has no test hooks. version {short} ({build}), encryption exempt flag false")
PY
