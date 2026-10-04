#!/usr/bin/env bash
# Builds build/FBCore.xcframework from rust/fbcore for device and simulator (macOS + Xcode only).
#   scripts/build-xcframework.sh            release build
#   PROFILE=dev scripts/build-xcframework.sh  debug build (faster, slower cores)
#
# Slices: aarch64-apple-ios (device) and aarch64-apple-ios-sim (Apple-silicon simulator).
# The header is checked against the committed rust/fbcore/include/fbcore.h, so a stale header
# fails the build instead of shipping a mismatched ABI.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
rust="$root/rust"
out="$root/build"
profile="${PROFILE:-release}"
profile_dir="$([[ "$profile" == dev ]] && echo debug || echo "$profile")"
targets=(aarch64-apple-ios aarch64-apple-ios-sim)
target_dir="${CARGO_TARGET_DIR:-$rust/target}"

export PATH="$HOME/.cargo/bin:$PATH"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-17.0}"
# Private git deps (GBA_Emulator, crabapple) go through git and its credential helper.
export CARGO_NET_GIT_FETCH_WITH_CLI=true

"$root/scripts/gen-header.sh" --check

for t in "${targets[@]}"; do
    echo "==> cargo build --profile $profile --target $t -p fbcore"
    (cd "$rust" && cargo build --locked --profile "$profile" --target "$t" -p fbcore)
    "$root/scripts/check-symbols.sh" "$target_dir/$t/$profile_dir/libfbcore.a"
done

headers="$out/fbcore-headers"
rm -rf "$headers" "$out/FBCore.xcframework"
mkdir -p "$headers"
cp "$rust/fbcore/include/fbcore.h" "$headers/"
cat > "$headers/module.modulemap" <<'EOF'
module FBCore {
    header "fbcore.h"
    export *
}
EOF

args=()
for t in "${targets[@]}"; do
    args+=(-library "$target_dir/$t/$profile_dir/libfbcore.a" -headers "$headers")
done
xcodebuild -create-xcframework "${args[@]}" -output "$out/FBCore.xcframework"

echo "==> $out/FBCore.xcframework"
du -sh "$out/FBCore.xcframework"
