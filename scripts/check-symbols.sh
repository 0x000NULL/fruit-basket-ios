#!/usr/bin/env bash
# Fails unless a libfbcore.a defines, as real global code (T with an address), exactly the
# functions declared in fbcore.h. Bitcode-only members (no address) do not count: Xcode's
# linker cannot use them.
#   scripts/check-symbols.sh <libfbcore.a> [<fbcore.h>]
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
lib="$1"
header="${2:-$root/rust/fbcore/include/fbcore.h}"

# Prefer the platform nm on macOS (what ld sees); else LLVM's from rustup's llvm-tools.
if [[ "$(uname -s)" == Darwin ]]; then
    nm_cmd=(xcrun nm)
else
    nm_bin="$(ls "$(rustc --print sysroot)"/lib/rustlib/*/bin/llvm-nm* 2>/dev/null | head -1 || true)"
    [[ -n "$nm_bin" ]] || { echo "llvm-nm not found: rustup component add llvm-tools" >&2; exit 1; }
    nm_cmd=("$nm_bin")
fi

# Every core's prefix (fb_gba_, fb_nes_, fb_gb_, later fb_snes_...) plus fbcore_.
want="$(grep -oE '\b(fb_[a-z]+|fbcore)_[a-z0-9_]+\(' "$header" | tr -d '(' | sort -u)"
have="$("${nm_cmd[@]}" -gU "$lib" 2>/dev/null \
    | awk '$1 ~ /^[0-9a-fA-F]+$/ && $2 == "T" { print $3 }' \
    | sed 's/^_//' | grep -E '^(fb_[a-z]+|fbcore)_' | sort -u || true)"

missing="$(comm -23 <(echo "$want") <(echo "$have"))"
extra="$(comm -13 <(echo "$want") <(echo "$have"))"
n_want="$(echo "$want" | grep -c .)"
n_have="$(echo "$have" | grep -c . || true)"

if [[ -n "$missing" || -n "$extra" ]]; then
    echo "check-symbols: $lib exports $n_have of the $n_want functions in fbcore.h" >&2
    [[ -n "$missing" ]] && echo "missing:" $missing >&2
    [[ -n "$extra" ]] && echo "not in the header:" $extra >&2
    exit 1
fi
echo "check-symbols: $(basename "$(dirname "$(dirname "$lib")")")/$(basename "$lib"): all $n_want fbcore.h functions exported"
