#!/usr/bin/env bash
# Regenerates rust/fbcore/include/fbcore.h.
#   scripts/gen-header.sh           write the header
#   scripts/gen-header.sh --check   fail if the committed header is out of date (CI)
#
# cbindgen only emits the functions of the crate it is pointed at (functions in dependencies are
# skipped even with parse_deps), so it runs once per crate and the fragments are stitched into
# one header. Every core is optional except gba-ffi, which supplies the v1.0 shared types; a core
# not in fbcore's dependencies is simply skipped, so any combination of branches builds.
#   gba-ffi            v1.0 shared types (FbCore, FbStatus, FbInfo) + fb_gba_*
#   nes-ffi            fb_nes_*
#   <first v1.1 core>  v1.1 shared types (FbDisplay, FbDisplayFlags), types only (v11-types.toml)
#   olive-ffi          fb_gb_*
#   snes-ffi           fb_snes_*
#   <first v1.2 core>  v1.2 shared types (FB_MAX_SCREENS, FbScreenRect, FbScreens), types only
#                      (v12-types.toml)
#   pear-ffi           fb_pear_*
#   <first v1.3 core>  v1.3 shared types (FB_DISPLAY_ASPECT_4_3, FbPadKind, FbFile), types only
#                      (v13-types.toml)
#   fig-ffi            fb_fig_*
#   coconut-ffi        fb_coconut_* (v1.3 without FbFile or FbPadKind: the 4:3 flag comes from fig-ffi)
#   kiwi-ffi           fb_kiwi_* (v1.0 + v1.1 types only)
#   cherry-ffi         fb_cherry_* (v1.0 + v1.1 types only)
#   durian-ffi         fb_durian_* and FbDurianCab (v1.4; FbFile comes from fig-ffi)
#   plum-ffi           fb_plum_* (v1.0 + v1.1 types and the 4:3 flag)
#   kumquat-ffi        fb_kumquat_* (v1.6; FbFile comes from fig-ffi)
#   starfruit-ffi      fb_starfruit_* (v1.5; the 4:3 flag and FbPadKind come from fig-ffi)
#   fbcore             fbcore_*
# Shared types are excluded from every other fragment; fbcore const-asserts that all crates agree.
# The crate sources are found through `cargo metadata` (git checkouts of the pinned revs).
set -euo pipefail

export PATH="$HOME/.cargo/bin:$PATH"
# The FFI crates are private git deps; let git's credential helper (or CI's env config) fetch them.
export CARGO_NET_GIT_FETCH_WITH_CLI=true

root="$(cd "$(dirname "$0")/.." && pwd)"
rust="$root/rust"
cfg="$rust/fbcore/cbindgen"
header="$rust/fbcore/include/fbcore.h"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

command -v cbindgen >/dev/null || { echo "cbindgen not found: cargo install cbindgen --locked" >&2; exit 1; }
# First python that actually runs (on Windows, `python3` can be the Store alias stub).
py=""
for c in python3 python; do
    if "$c" -c 'pass' >/dev/null 2>&1; then py="$c"; break; fi
done
[[ -n "$py" ]] || { echo "python3 not found" >&2; exit 1; }

# package name -> directory of its Cargo.toml, for every package cargo resolved.
(cd "$rust" && cargo metadata --format-version 1 --locked) | "$py" -c '
import json, os, sys
for p in json.load(sys.stdin)["packages"]:
    print(p["name"] + "\t" + os.path.dirname(p["manifest_path"]))
' > "$work/packages.tsv"

crate_dir() { awk -F'\t' -v n="$1" '$1 == n { print $2; exit }' "$work/packages.tsv"; }

frag() { # <crate-name> <config> <out>
    local dir
    dir="$(crate_dir "$1")"
    (cd "$rust" && cbindgen --quiet --config "$2" --crate "$1" --output "$3" "$dir")
    tr -d '\r' < "$3" > "$3.lf" && mv "$3.lf" "$3"
}

# CORE-ABI spells enum values with an FB_ prefix; cbindgen produced the ScreamingSnakeCase name.
prefix_fb() { # <enum-name> <file>
    awk -v e="$1" '$0 ~ "^typedef enum " e { in_enum = 1 }
         in_enum && /^  [A-Z_]+ = / { sub(/^  /, "  FB_") }
         $0 ~ "^} " e ";" { in_enum = 0 }
         { print }' "$2" > "$2.fb" && mv "$2.fb" "$2"
}

# Each fragment: crate, config, section title.
sections=()
add_section() { # <crate> <config> <title> <outfile>
    frag "$1" "$2" "$4"
    sections+=("$3|$4")
}

[[ -n "$(crate_dir gba-ffi)" ]] || { echo "gba-ffi is missing: it supplies the v1.0 shared types" >&2; exit 1; }
add_section gba-ffi "$cfg/gba.toml" "v1.0 shared types + Strawberry (GBA), from gba-ffi" "$work/gba.h"
prefix_fb FbStatus "$work/gba.h"
for v in FB_OK FB_ERR_ARG FB_ERR_ROM FB_ERR_BIOS FB_ERR_STATE FB_ERR_SAVE FB_ERR_PANIC; do
    grep -q "^  $v = " "$work/gba.h" || { echo "fbcore.h: FbStatus has no $v" >&2; exit 1; }
done

[[ -z "$(crate_dir nes-ffi)" ]] || add_section nes-ffi "$cfg/nes.toml" "Crabapple (NES), from nes-ffi" "$work/nes.h"

# v1.1 shared types from the first v1.1 core present.
for v11 in olive-ffi snes-ffi; do
    if [[ -n "$(crate_dir "$v11")" ]]; then
        add_section "$v11" "$cfg/v11-types.toml" "v1.1 shared types, from $v11" "$work/v11.h"
        prefix_fb FbDisplayFlags "$work/v11.h"
        grep -q "^  FB_DISPLAY_VARIABLE_SIZE = " "$work/v11.h" || { echo "fbcore.h: FbDisplayFlags has no FB_DISPLAY_VARIABLE_SIZE" >&2; exit 1; }
        grep -q "^typedef struct FbDisplay {" "$work/v11.h" || { echo "fbcore.h: FbDisplay missing" >&2; exit 1; }
        break
    fi
done

[[ -z "$(crate_dir olive-ffi)" ]] || add_section olive-ffi "$cfg/gb.toml" "Olive (Game Boy / Color), from olive-ffi" "$work/gb.h"
[[ -z "$(crate_dir snes-ffi)" ]] || add_section snes-ffi "$cfg/snes.toml" "Mulberry (SNES), from snes-ffi" "$work/snes.h"

# v1.2 shared types from the first v1.2 core present.
for v12 in pear-ffi; do
    if [[ -n "$(crate_dir "$v12")" ]]; then
        add_section "$v12" "$cfg/v12-types.toml" "v1.2 shared types, from $v12" "$work/v12.h"
        grep -q "^#define FB_MAX_SCREENS 4" "$work/v12.h" || { echo "fbcore.h: FB_MAX_SCREENS missing" >&2; exit 1; }
        grep -q "^typedef struct FbScreenRect {" "$work/v12.h" || { echo "fbcore.h: FbScreenRect missing" >&2; exit 1; }
        grep -q "^typedef struct FbScreens {" "$work/v12.h" || { echo "fbcore.h: FbScreens missing" >&2; exit 1; }
        break
    fi
done

[[ -z "$(crate_dir pear-ffi)" ]] || add_section pear-ffi "$cfg/pear.toml" "Pear (Nintendo DS), from pear-ffi" "$work/pear.h"

# v1.3 shared types from the first v1.3 core present.
for v13 in fig-ffi; do
    if [[ -n "$(crate_dir "$v13")" ]]; then
        add_section "$v13" "$cfg/v13-types.toml" "v1.3 shared types, from $v13" "$work/v13.h"
        prefix_fb FbPadKind "$work/v13.h"
        for v in FB_PAD_NONE FB_PAD_DIGITAL FB_PAD_DUALSHOCK; do
            grep -q "^  $v = " "$work/v13.h" || { echo "fbcore.h: FbPadKind has no $v" >&2; exit 1; }
        done
        grep -q "^#define FB_DISPLAY_ASPECT_4_3 " "$work/v13.h" || { echo "fbcore.h: FB_DISPLAY_ASPECT_4_3 missing" >&2; exit 1; }
        grep -q "^typedef struct FbFile {" "$work/v13.h" || { echo "fbcore.h: FbFile missing" >&2; exit 1; }
        break
    fi
done

[[ -z "$(crate_dir fig-ffi)" ]] || add_section fig-ffi "$cfg/fig.toml" "Fig (PlayStation), from fig-ffi" "$work/fig.h"
[[ -z "$(crate_dir coconut-ffi)" ]] || add_section coconut-ffi "$cfg/coconut.toml" "Coconut (Atari 2600), from coconut-ffi" "$work/coconut.h"
[[ -z "$(crate_dir kiwi-ffi)" ]] || add_section kiwi-ffi "$cfg/kiwi.toml" "Kiwi (PC Engine), from kiwi-ffi" "$work/kiwi.h"
[[ -z "$(crate_dir cherry-ffi)" ]] || add_section cherry-ffi "$cfg/cherry.toml" "Cherry (Master System / Game Gear), from cherry-ffi" "$work/cherry.h"
[[ -z "$(crate_dir durian-ffi)" ]] || add_section durian-ffi "$cfg/durian.toml" "Durian (Neo Geo), from durian-ffi" "$work/durian.h"
[[ -z "$(crate_dir plum-ffi)" ]] || add_section plum-ffi "$cfg/plum.toml" "Plum (Genesis / Mega Drive), from plum-ffi" "$work/plum.h"
[[ -z "$(crate_dir kumquat-ffi)" ]] || add_section kumquat-ffi "$cfg/kumquat.toml" "Kumquat (PlayStation Portable), from kumquat-ffi" "$work/kumquat.h"
[[ -z "$(crate_dir starfruit-ffi)" ]] || add_section starfruit-ffi "$cfg/starfruit.toml" "Starfruit (Nintendo 64), from starfruit-ffi" "$work/starfruit.h"
add_section fbcore "$cfg/fbcore.toml" "build info, from fbcore" "$work/fbcore.h"

{
    cat <<'EOF'
/* fbcore.h: the C ABI of FBCore.xcframework (docs/CORE-ABI.md).
 * Generated by scripts/gen-header.sh from the linked cores and fbcore with cbindgen.
 * Do not edit. */

#ifndef FBCORE_H
#define FBCORE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif
EOF
    for s in "${sections[@]}"; do
        printf '\n/* ---- %s ---- */\n\n' "${s%%|*}"
        cat "${s#*|}"
    done
    cat <<'EOF'

#ifdef __cplusplus
}  /* extern "C" */
#endif

#endif /* FBCORE_H */
EOF
} | cat -s > "$work/out.h"

if [[ "${1:-}" == "--check" ]]; then
    if ! diff -u "$header" "$work/out.h"; then
        echo "fbcore.h is stale: run scripts/gen-header.sh and commit it" >&2
        exit 1
    fi
    echo "fbcore.h is up to date"
else
    mkdir -p "$(dirname "$header")"
    cp "$work/out.h" "$header"
    echo "wrote ${header#"$root/"}"
fi
