#!/usr/bin/env bash
# Exports the screenshot tour's attachments from an .xcresult as <name>.png (macOS + Xcode).
#   scripts/export-screenshots.sh build/Tour.xcresult build/screenshots
#
# Uses `xcrun xcresulttool export attachments` (Xcode 16+), which writes the files plus a
# manifest.json; this script renames each file to the XCTAttachment name the tour set
# ("01-library.png", ...), so names stay stable across runs and milestones.
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "usage: $0 <path.xcresult> <output-dir>" >&2
    exit 2
fi
result="$1"
out="$2"
[[ -d "$result" ]] || { echo "no such result bundle: $result" >&2; exit 1; }

raw="$(mktemp -d)"
trap 'rm -rf "$raw"' EXIT

if ! xcrun xcresulttool export attachments --path "$result" --output-path "$raw"; then
    echo "xcresulttool export attachments failed; check 'xcrun xcresulttool export attachments --help' for this Xcode" >&2
    exit 1
fi
[[ -f "$raw/manifest.json" ]] || { echo "no manifest.json from xcresulttool (format changed?)" >&2; ls -la "$raw" >&2; exit 1; }

mkdir -p "$out"
python3 - "$raw" "$out" <<'PY'
import json, os, re, shutil, sys

raw, out = sys.argv[1], sys.argv[2]
with open(os.path.join(raw, "manifest.json")) as f:
    manifest = json.load(f)

# The manifest is a list of tests, each with "attachments". Accept either shape defensively.
tests = manifest if isinstance(manifest, list) else manifest.get("tests", [])
count = 0
for test in tests:
    for a in test.get("attachments", []):
        exported = a.get("exportedFileName")
        if not exported:
            continue
        human = a.get("suggestedHumanReadableName") or exported
        stem, ext = os.path.splitext(human)
        # Xcode appends "_<index>_<UUID>" to the attachment name; strip it back off.
        stem = re.sub(r"_\d+_[0-9A-Fa-f-]{36}$", "", stem)
        shutil.copyfile(os.path.join(raw, exported), os.path.join(out, stem + (ext or ".png")))
        count += 1
        print(f"{stem}{ext or '.png'}")
print(f"exported {count} attachment(s) to {out}", file=sys.stderr)
if count == 0:
    sys.exit("no attachments found")
PY
