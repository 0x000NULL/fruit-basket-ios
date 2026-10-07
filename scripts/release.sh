#!/usr/bin/env bash
# Archives Fruit Basket (Release), checks it, and uploads it to TestFlight. macOS + Xcode.
#
#   scripts/release.sh                     archive + export + upload
#   scripts/release.sh --no-upload         archive only (signing may fail if there's no key yet)
#   scripts/release.sh --marketing 0.2.0   override project.yml's MARKETING_VERSION for this build
#   scripts/release.sh --check-only        only verify the API key and the App Store Connect app
#                                          record (scripts/asc-check.py); builds nothing
#
# Environment:
#   ASC_KEY_ID      App Store Connect API key ID           (required to upload)
#   ASC_ISSUER_ID   App Store Connect issuer ID            (required to upload)
#   ASC_KEY_PATH    the .p8; default ~/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8,
#                   where Xcode and altool look for it
#   BUILD_NUMBER    default: UTC timestamp YYYYMMDD.HHMM, so local and CI builds always increase
#
# Signing is automatic: -allowProvisioningUpdates with the API key lets Xcode create or reuse
# certificates and profiles. This script NEVER touches the keychain. Run it from a normal
# logged-in Terminal, where the login keychain is available. .github/workflows/testflight.yml
# calls it too, which only works once cloud signing needs no local identity (docs/RELEASING.md).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"

upload=1
marketing=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-upload) upload=0 ;;
        --check-only) exec python3 "$root/scripts/asc-check.py" ;;
        --marketing) marketing="${2:?--marketing needs a version}"; shift ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

build="${BUILD_NUMBER:-$(date -u +%Y%m%d.%H%M)}"
archive="build/FruitBasket.xcarchive"
mkdir -p build

say() { printf '\n==> %s\n' "$*"; }
fail() { printf 'release.sh: %s\n' "$*" >&2; exit 1; }

# ---- preflight -----------------------------------------------------------------------------
say "Preflight"
for tool in xcodebuild cargo cbindgen xcodegen python3; do
    command -v "$tool" >/dev/null || fail "$tool not found"
done
xcodebuild -showComponent MetalToolchain 2>&1 | grep -qiE "status: *installed" \
    || fail "Metal Toolchain missing: xcodebuild -downloadComponent MetalToolchain"

auth=()
if [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
    key="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
    [[ -f "$key" ]] || fail "API key not found at $key (set ASC_KEY_PATH)"
    auth=(-authenticationKeyPath "$key" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
    echo "API key: $ASC_KEY_ID"
elif [[ $upload == 1 ]]; then
    fail "uploading needs ASC_KEY_ID and ASC_ISSUER_ID (and the .p8); use --no-upload for a dry run"
else
    echo "No API key: archiving with whatever signing Xcode has (may fail; dry run)"
fi
if [[ -n "$marketing" ]]; then
    version="$marketing" version_from="--marketing"
else
    version="$(grep -m1 'MARKETING_VERSION:' project.yml | sed -E 's/.*:[[:space:]]*"?([^"[:space:]]*)"?.*/\1/' || true)"
    version_from="project.yml"
fi
[[ "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail "bad marketing version '$version' (from $version_from)"
echo "Version $version (from $version_from), build $build"

# ---- build ---------------------------------------------------------------------------------
say "FBCore.xcframework"
scripts/build-xcframework.sh

say "XcodeGen"
xcodegen generate

say "Archive (Release)"
extra=()
[[ -n "$marketing" ]] && extra+=("MARKETING_VERSION=$marketing")
set +e
xcodebuild archive \
    -project FruitBasket.xcodeproj \
    -scheme FruitBasket \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "$archive" \
    -allowProvisioningUpdates \
    ${auth[@]+"${auth[@]}"} \
    CURRENT_PROJECT_VERSION="$build" \
    ${extra[@]+"${extra[@]}"} \
    > build/archive.log 2>&1
status=$?
set -e
grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" build/archive.log | sort -u | tail -40 || true
if [[ $status -ne 0 ]]; then
    if grep -qiE "signing certificate|provisioning profile|errSecInternalComponent|keychain|No Account" build/archive.log; then
        fail "archive failed at code signing (full log: build/archive.log). Locally: the API key must have the Admin role (docs/RELEASING.md). In CI: cloud signing isn't enough on this runner; release with scripts/release.sh from a logged-in Terminal."
    fi
    fail "archive failed (full log: build/archive.log)"
fi

say "Checks"
app="$archive/Products/Applications/FruitBasket.app"
[[ -d "$app" ]] || fail "no app in the archive"
[[ ! -e "$app/TestROMs" ]] || fail "TestROMs/ ended up in the Release app"
[[ -f "$app/PrivacyInfo.xcprivacy" ]] || fail "PrivacyInfo.xcprivacy missing from the app"
scripts/check-symbols.sh "${CARGO_TARGET_DIR:-$root/rust/target}/aarch64-apple-ios/release/libfbcore.a"
/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$app/Info.plist"
shipped="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Info.plist")"
[[ "$shipped" == "$version" ]] || fail "the archive says version $shipped, expected $version"
echo "Version $shipped"

if [[ $upload == 0 ]]; then
    say "Archived (no upload): $archive"
    exit 0
fi

# ---- export + upload -----------------------------------------------------------------------
say "Export and upload"
set +e
xcodebuild -exportArchive \
    -archivePath "$archive" \
    -exportOptionsPlist scripts/ExportOptions.plist \
    -exportPath build/export \
    -allowProvisioningUpdates \
    "${auth[@]}" \
    > build/export.log 2>&1
status=$?
set -e
grep -E "error:|Upload|EXPORT (SUCCEEDED|FAILED)" build/export.log | sort -u | tail -40 || true
if [[ $status -ne 0 ]]; then
    if grep -qi "cloud-managed distribution certificates" build/export.log; then
        fail "export failed: the API key isn't Admin. Cloud signing needs an Admin key (docs/RELEASING.md step 3)."
    fi
    fail "export/upload failed (full log: build/export.log)"
fi
say "Uploaded build $build. It shows in TestFlight after App Store Connect processing (5-30 min)."
