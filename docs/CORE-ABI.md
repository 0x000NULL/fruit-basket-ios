# Core ABI (v1.1)

This is the C ABI that every emulator core exposes to the iOS app. Strawberry implements it in
`GBA_Emulator/gba-ffi` with the prefix `fb_gba_`. Crabapple implements it in `crabapple/nes-ffi`
with the prefix `fb_nes_`. All function sets have the same shape, so Swift can wrap them in one
`FruitCore` protocol.

The Android twin (`fruit-basket-android`) links the same ABI and uses this document as its
source of truth too. See [WORKING-NOTES](WORKING-NOTES.md#the-android-twin).

**v1.1** (approved 2026-10-04) adds functions for Mulberry (SNES, `fb_snes_`) and Olive (Game
Boy / Game Boy Color, `fb_gb_`). It is purely additive: the shipped v1.0 cores (Strawberry,
Crabapple) don't change. See [v1.1 additions](#v11-additions).

**Linked today (main `69b119a`; TestFlight 0.4.0 has the same pins except nes-ffi v0.12.1):**

| Core | Crate (repo) | Prefix | ABI | Pin |
|---|---|---|---|---|
| Strawberry (GBA) | `gba-ffi` (GBA_Emulator) | `fb_gba_` | 1.0 | v1.7.1 `064d643` |
| Crabapple (NES) | `nes-ffi` (crabapple) | `fb_nes_` | 1.0 | v1.0.0 `a1e3fab` |
| Olive (GB/GBC) | `olive-ffi` (olive) | `fb_gb_` | 1.1 | v0.3.0 `ac01397` |
| Mulberry (SNES) | `snes-ffi` (mulberry) | `fb_snes_` | 1.1 | v0.3.1 `fbb2790` |

`fbcore.h` declares 83 functions. The release pins changed no signatures or layouts.

## Crate layout

- **The FFI crates** (`gba-ffi`, `nes-ffi`, `olive-ffi`, `snes-ffi`) are `crate-type = ["rlib"]`
  and must not be `staticlib`. They live
  in the emulator repos, next to the core whose API they wrap. Each exports `#[unsafe(no_mangle)]
  pub extern "C"` functions and depends only on its core (with `savestate` enabled), plus anything
  pure-Rust it needs. They must not depend on minifb, cpal, gilrs, `dirs`, zip or clap.
- **`fruit-basket-ios/rust/fbcore`** is the only `staticlib`. It depends on every FFI crate,
  pinned by git rev (release tags for Olive and Mulberry), and re-exports their symbols. Two Rust staticlibs in one app would duplicate std's
  symbols, which is why there is only one.
- **The header.** cbindgen does not emit functions from dependency crates, so `scripts/gen-header.sh`
  runs it once per crate (gba-ffi: the v1.0 shared types plus `fb_gba_*`; nes-ffi: `fb_nes_*`;
  then a types-only run for the v1.1 shared types `FbDisplay`/`FbDisplayFlags` on the first v1.1
  crate present, olive-ffi else snes-ffi; then `fb_gb_*`, `fb_snes_*` and `fbcore_*`, with the
  shared types excluded) and stitches `fbcore.h` together. A core missing from fbcore's
  dependencies is skipped, so any combination builds. `--check` fails if the committed header is
  stale.
- **Shared types are duplicated in Rust and must stay identical.** Both FFI crates define
  `#[repr(C)] enum FbStatus { Ok = 0, ErrArg, ErrRom, ErrBios, ErrState, ErrSave, ErrPanic }` and
  `#[repr(C)] struct FbInfo` with the six `u32` fields below, under exactly those Rust names.
  cbindgen renames the variants to `FB_OK`, `FB_ERR_*`. fbcore const-asserts that every crate
  agrees (`assert_v1_types!`, and `assert_v1_1_types!` for `FbDisplay` and `FbDisplayFlags` in
  the v1.1 crates), so drift fails to compile.
- **Targets that must build:** `aarch64-apple-ios` and `aarch64-apple-ios-sim`. Each FFI crate's
  owner checks both on Windows with `cargo build --target ... -p <crate>`.
- **No cross-crate LTO in fbcore** (`lto = false`). With LTO, Cargo builds the FFI crates as
  bitcode-only objects, and the staticlib exports only fbcore's own symbols. Xcode's linker
  can't read the bitcode members. `scripts/check-symbols.sh` fails the build unless every
  function in `fbcore.h` is a real exported symbol.

## Rules for every function

- **Handles.** A core is an opaque `FbCore*`: a `Box` turned into a raw pointer by `create` and
  freed by `destroy`. Every function accepts NULL and returns an error or zero, never undefined
  behaviour.
- **Panics.** No panic may cross the boundary. Wrap each body in `std::panic::catch_unwind`. After
  a panic the core is *poisoned*: every later call returns `FB_ERR_PANIC` or zero, until `destroy`.
- **Threads.** A core is not thread-safe. The app calls one core from one thread at a time.
- **Allocation.** The core never takes ownership of a caller buffer. Buffers the core allocates
  (save states) go back through `fb_<x>_buffer_free`.
- **Strings.** UTF-8, NUL-terminated, borrowed only for the duration of the call.
- **Version.** `fb_<x>_abi_version()` returns the major version, `1`. Bump it only on a breaking
  signature or semantic change, and record the change below. Additive revisions raise the minor:
  v1.1 cores also export `fb_<x>_abi_minor()` returning `1`. A core without it is v1.0.

## Types (shared, defined once in fbcore.h)

```c
typedef struct FbCore FbCore;            // opaque

typedef enum FbStatus {
    FB_OK          = 0,
    FB_ERR_ARG     = 1,   // NULL or bad length
    FB_ERR_ROM     = 2,   // ROM rejected (too small or large, bad header, unsupported mapper)
    FB_ERR_BIOS    = 3,   // GBA only: an LLE BIOS was not 16 KiB
    FB_ERR_STATE   = 4,   // state from another core, wrong version or corrupt
    FB_ERR_SAVE    = 5,   // cartridge has no save RAM, or the size is wrong
    FB_ERR_PANIC   = 6,   // core poisoned
} FbStatus;

typedef struct FbInfo {
    uint32_t width, height;     // native picture: GBA 240x160, NES 256x240
    uint32_t fps_num, fps_den;  // exact refresh: GBA 16777216/280896, NES NTSC 39375000/655171 (PAL from region)
    uint32_t sample_rate;       // always 48000: what audio_read produces
    uint32_t ports;             // GBA 1, NES 2
} FbInfo;
```

### Input mask (one layout for every core, per port)

| bit | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| button | A | B | Select | Start | Right | Left | Up | Down | R | L | X (v1.1) | Y (v1.1) |

Bits 0–9 are the GBA hardware bit order.
- NES remaps them to `nes_core::Buttons` and ignores bits 8–11.
- GBA masks with 0x3FF, so it ignores 10–11.
- Game Boy uses 0–7.
- SNES uses all twelve. Face positions: A east, B south, X north, Y west.

A bit set to 1 means pressed. Turbo, fast-forward and rewind are app-side behaviour, not input
bits.

## Functions

`<x>` is `gba` or `nes`.

```c
uint32_t  fb_<x>_abi_version(void);

// Create from a ROM image in memory. The core copies the bytes, so the caller may free them.
// Unzipping is the app's job. On failure, returns NULL and writes the status to *out (if out != NULL).
// GBA: bios/bios_len = NULL/0 selects HLE (the default; no BIOS file needed).
// NES: bios is ignored; pass NULL/0. The region is detected from the header/CRC.
FbCore*   fb_<x>_create(const uint8_t* rom, size_t rom_len,
                        const uint8_t* bios, size_t bios_len, FbStatus* out);
void      fb_<x>_destroy(FbCore* core);
FbInfo    fb_<x>_info(const FbCore* core);
FbStatus  fb_<x>_reset(FbCore* core);

// Run to the next V-Blank. Returns FB_OK, or FB_ERR_PANIC. A jammed or stopped CPU is still
// FB_OK: the frame simply doesn't change.
FbStatus  fb_<x>_run_frame(FbCore* core);

// width*height pixels, RGBA8888, bytes in memory order R,G,B,A, A = 255. Row stride = width*4.
// Valid until the next run_frame, load_state, reset or destroy. The conversion (GBA BGR555 LUT,
// NES palette plus emphasis) happens inside the FFI, once per run_frame.
const uint8_t* fb_<x>_framebuffer(const FbCore* core);

// Pull up to max_frames stereo frames (interleaved i16 L,R) at 48 kHz into out. Returns the
// number of frames written. The FFI resamples internally: GBA from 32768 Hz, or whatever
// SOUNDBIAS selects; NES is already 48 kHz. Unread samples are kept, up to a cap of about
// 200 ms (oldest dropped).
size_t    fb_<x>_audio_read(FbCore* core, int16_t* out, size_t max_frames);

void      fb_<x>_set_input(FbCore* core, uint32_t port, uint32_t mask);

// Battery save. size is 0 if the cartridge has none.
size_t    fb_<x>_sram_size(const FbCore* core);
size_t    fb_<x>_sram_read(const FbCore* core, uint8_t* out, size_t cap);    // returns bytes copied
FbStatus  fb_<x>_sram_write(FbCore* core, const uint8_t* data, size_t len);  // call after create, before the first frame
bool      fb_<x>_sram_dirty(const FbCore* core);                             // true if written since the last sram_read

// Save states: the core's own versioned format, without the ROM. The core allocates; free with buffer_free.
FbStatus  fb_<x>_state_save(FbCore* core, uint8_t** out, size_t* out_len);
FbStatus  fb_<x>_state_load(FbCore* core, const uint8_t* data, size_t len);
void      fb_<x>_buffer_free(uint8_t* ptr, size_t len);
```

### Core-specific extras

```c
// GBA
void      fb_gba_set_rtc(FbCore* core, int64_t local_unix_secs);  // clock carts; the app passes local time
void      fb_gba_set_sun_level(FbCore* core, uint8_t level);       // Boktai solar sensor, 0 = dark

// NES
// Zapper on port 2. present=false unplugs it. x and y are in native pixels; -1,-1 means off-screen.
void      fb_nes_set_zapper(FbCore* core, bool present, int32_t x, int32_t y, bool trigger);
// Newline-separated codes (Game Genie 6/8 letters, AAAA:VV, AAAA?CC:VV, + chains). An empty
// string clears them. Returns the number of codes applied; codes that fail to parse are skipped.
// The number skipped goes to *rejected (if not NULL).
uint32_t  fb_nes_set_cheats(FbCore* core, const char* codes_utf8, uint32_t* rejected);
```

Rewind is app-side in v1. The app keeps a ring of `state_save` snapshots, as shipped one every 2
frames under a 32 MB budget (NES states are 13–21 KB, so about 50 s). It steps back by loading a
snapshot and running one input-free frame. If profiling says otherwise, a native rewind can be
added in v2.

As shipped, the app doesn't use `fb_nes_set_zapper` or `fb_gba_set_sun_level` yet; there is no
UI for them. `fb_nes_set_cheats` is used, through the Game sheet's per-game Settings.

## Tests each FFI crate ships (on Windows, no commercial ROMs)

1. NULL safety: every function called with a NULL core returns an error or zero without crashing.
2. Create from a test ROM the repo already uses (homebrew, or a test-suite ROM such as nestest or
   a blargg ROM), then run 120 frames. The framebuffer is width*height*4 bytes, A = 255
   throughout, and not all one colour once the ROM has drawn something.
3. Audio: after 60 frames, `audio_read` yields 48000 ± 2% frames per emulated second.
4. State round trip: save at frame 60, run 60 more frames and hash the framebuffer, load, run 60
   frames again, and get the same hash.
5. SRAM round trip on a cartridge with a battery (if a free test ROM has one; otherwise test the
   size and dirty flag on what's available).
6. Garbage ROM → NULL with `FB_ERR_ROM`. A state from the other core, or random bytes →
   `FB_ERR_STATE`.
7. `cargo build --target aarch64-apple-ios -p <crate>` and `--target aarch64-apple-ios-sim` both
   succeed.

## v1.1 additions

Approved on 2026-10-04 for **Mulberry** (SNES, No. 8, `fb_snes_`) and **Olive** (Game
Boy / Game Boy Color, No. 9, `fb_gb_`). Phone mocks: `docs/mocks/mulberry-olive/` (README lists
the decisions).

### Compatibility rule

v1.1 is **additive**. Nothing in v1.0 changes: no signature, no struct layout, no meaning.
- **Shipped cores stay as they are.** Strawberry and Crabapple keep `fb_<x>_abi_version()
  == 1` and need no change to keep working.
- **New cores implement all of v1.0, plus the v1.1 functions marked for them.** "Optional" is per
  core, decided at build time: fbcore links every core statically, and the stitched `fbcore.h`
  declares only what each crate exports. Swift calls a v1.1 function only on the cores whose
  wrapper declares it. There are no weak symbols and no runtime lookup.
- **Versioning.** `fb_<x>_abi_version()` stays the major version (1). v1.1 cores also export
  `uint32_t fb_<x>_abi_minor(void)`, which returns 1. A core without `abi_minor` is v1.0.
- **`FbInfo` is not extended.** It's returned by value, so adding fields would break v1.0
  callers. New per-core facts go in a separate struct and call (`FbDisplay`, below).

### 1. Input: X and Y (SNES)

Two bits appended to the mask (the table under Types shows the full layout). v1.0 cores already
ignore unknown bits (NES ignores 8–9, and GBA masks with 0x3FF), so nothing breaks.

| bit | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | **10** | **11** |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| button | A | B | Select | Start | Right | Left | Up | Down | R | L | **X** | **Y** |

- SNES uses all twelve bits. The layout matches SNES face positions: A east, B south, X north,
  Y west.
- Game Boy (Olive) uses bits 0–7 and ignores 8–11.
- The app's controller mapping for Mulberry maps gamepad buttons by position (Nintendo layout),
  as UI-SPEC §4.6 does for A/B.
- `FbInfo.ports` is 2 for SNES (two pads; no multitap in v1.1).

### 2. Variable picture size (SNES)

SNES output changes size at runtime, sometimes mid-game: 256 or 512 wide (hi-res), 224 or 239
tall, doubled to 448/478 when interlaced. v1.0 assumes a fixed `width × height`.

The additions:

```c
typedef enum FbDisplayFlags {
    FB_DISPLAY_VARIABLE_SIZE = 1 << 0,  // frame size can change between frames (SNES)
} FbDisplayFlags;

typedef struct FbDisplay {
    uint32_t base_width, base_height;   // the nominal picture the app scales: SNES 256x224 (239 PAL), GB 160x144
    uint32_t max_width,  max_height;    // the largest frame the core can produce: SNES 512x478, GB 160x144
    uint32_t tv_par_num, tv_par_den;    // pixel aspect for a "TV" display option: SNES 8/7, GB 1/1
    uint32_t flags;                     // FbDisplayFlags
} FbDisplay;

FbDisplay fb_<x>_display(const FbCore* core);                 // v1.1; constant for the core's lifetime

// v1.1. Size of the frame fb_<x>_framebuffer currently holds. Changes only on run_frame,
// load_state or reset. For fixed-size cores it always equals FbInfo.width x height.
void      fb_<x>_frame_size(const FbCore* core, uint32_t* width, uint32_t* height);
```

Rules for variable-size cores:
- `FbInfo.width/height` report the **base** size (SNES 256×224), so v1.0-style code still gets
  sensible numbers.
- `fb_<x>_framebuffer` points at the current frame: `frame_width × frame_height` RGBA8888
  pixels, row stride `frame_width × 4`, tightly packed. The pointer stays valid for the core's
  lifetime; the buffer is allocated at `max_width × max_height`. The contents are valid until
  the next `run_frame`, `load_state`, `reset` or `destroy`, as in v1.0.
- The app always scales from the **base** size. A hi-res frame (512 wide) or interlaced frame
  (448 tall) is drawn into the same rectangle as a base frame, so the picture doesn't jump when
  a game switches modes. Integer scale is computed on the base size (UI-SPEC §1.4). An even
  factor maps hi-res pixels exactly; an odd factor samples them nearest-neighbour.
- The app reads `frame_size` after every `run_frame` and re-sizes its texture when it changes.
  This is cheap: one call per frame.

Why not change `fb_<x>_framebuffer`'s signature to return the size: that would break v1.0.
A separate call keeps v1.0 untouched, and fixed-size cores can implement it trivially.

**Shared v1.1 types follow the v1.0 rule.** Every v1.1 crate defines `#[repr(C)] struct
FbDisplay`, with the seven `u32` fields above under exactly those names, and the
`FbDisplayFlags` values. `gen-header.sh` takes them from the first v1.1 crate and excludes them
from the others. fbcore const-asserts that the crates agree, as it does for `FbStatus` and
`FbInfo`.

### 3. Aspect ratio (display, not emulation)

Both are app-side display choices. The core only reports `tv_par` in `FbDisplay`.
- **Olive:** 160×144 square pixels, a **10:9** picture. No TV option. Mock decisions (phone, @3x):
  6× portrait, 8× landscape.
- **Mulberry:** 256×224 shown with **square pixels by default, an 8:7 picture**. There's a **4:3
  TV option** that stretches width by `tv_par` = 8/7 (256 × 8/7 ≈ 292.6 : 224 ≈ 4:3). In the TV
  option, the integer scale applies to height and width follows the aspect, so the horizontal
  scaling isn't integral (nearest-neighbour). Mock decisions (phone, @3x): 4× portrait, 5×
  landscape.
- The UI-SPEC rule that controls never cover the picture in Integer mode (§4.2) applies to both.

### 4. Game Boy extras (Olive)

```c
// v1.1, optional for gb. MBC3 cartridge clock; the app passes local time (same contract as
// fb_gba_set_rtc). Call after create and after every state_load. The clock's state travels in
// the bytes sram_read returns, so persist them exactly (as with GBA clock carts).
void      fb_gb_set_rtc(FbCore* core, int64_t local_unix_secs);

// v1.1, gb. The four shades for monochrome (DMG) games, lightest first, as 4 x RGB (12 bytes).
// Applied from the next run_frame. Ignored for Game Boy Color games, which keep their own
// colours. The app owns the palette choices ("Pea soup" default, "Pocket", "Backlight",
// "Paper") and whether they apply per game or to every Game Boy game.
FbStatus  fb_gb_set_dmg_palette(FbCore* core, const uint8_t rgb[12]);

// v1.1, gb. True if the running cartridge uses Game Boy Color features (CGB mode).
bool      fb_gb_is_color(const FbCore* core);
```

The palette is in the ABI because v1.0 does the colour conversion inside the FFI: the
framebuffer is already RGBA. Library sorting into Game Boy and Color doesn't need a core: the
app reads the CGB flag (header byte 0x143) from the ROM file itself.

### 5. SNES extras (Mulberry)

```c
// v1.1, optional for snes. The cartridge's enhancement chip for the "[CHIP] · battery save" line:
// a static NUL-terminated string such as "SuperFX", "SA-1", "DSP-1", "S-DD1", or "" for none.
// Never freed.
const char* fb_snes_cart_chip(const FbCore* core);
```

Saves: the app names SNES battery saves `.srm` (mock decision). That's app-side; the ABI
contract (`sram_size/read/write/dirty`) is unchanged.

### 6. Tests a v1.1 core adds (to the v1.0 list)

1. `abi_version() == 1` and `abi_minor() == 1`.
2. `display()` reports the documented base, max, tv_par and flags. `frame_size()` equals
   `FbInfo.width × height` for fixed-size cores.
3. SNES: a free test ROM that switches to hi-res or interlace changes `frame_size()`
   accordingly, without the framebuffer pointer changing. If no free ROM does this, test the
   state with a constructed mode switch.
4. Input: setting bits 10/11 has an effect on SNES and none on GB.
5. GB: `set_dmg_palette` changes a DMG picture's colours on the next frame and leaves a CGB
   picture unchanged; `is_color` matches the test ROM. With an MBC3 test ROM, `set_rtc` and the
   persisted bytes round-trip.

### Decisions (2026-10-04)

- **X/Y on bits 10 and 11.** This keeps v1.0 cores compatible; a reordered "SNES layout" would
  have broken them.
- **`tv_par` stays in the ABI** (`FbDisplay`), so a core can report a mode-dependent aspect
  rather than Swift hard-coding it.
- **A separate `fb_<x>_frame_size` call**, not a `framebuffer2(core, &w, &h)` variant.
  `fb_<x>_framebuffer` is unchanged.
- **The DMG palette is 12 RGB bytes** (four shades, lightest first), not an enum. The palette
  list ("Pea soup", "Pocket", "Backlight", "Paper") lives in the app.

## Changes

- v1 (2026-10-04): first version.
- v1 clarifications (2026-10-04, no ABI change): the header is stitched from per-crate cbindgen
  runs; the Rust spellings of `FbStatus` and `FbInfo` are fixed; the app calls `audio_read` from
  the emulation thread after each frame and feeds an SPSC ring that the audio render callback
  drains (never from the audio thread, since a core is single-threaded).
- Shipped (2026-10-04, TestFlight build 20261004.2122): gba-ffi at GBA_Emulator `10de245`,
  nes-ffi at crabapple `6f71cbb`, both ABI version 1. fbcore builds with `lto = false`.
- **v1.1** (2026-10-04, approved; additive, no change for v1.0 cores):
  - `fb_<x>_abi_minor()` returns 1.
  - Input bits 10 = X and 11 = Y.
  - `FbDisplay` / `fb_<x>_display()` (base and max size, `tv_par`, `FB_DISPLAY_VARIABLE_SIZE`)
    and `fb_<x>_frame_size()` for SNES variable picture size.
  - Game Boy: `fb_gb_set_rtc`, `fb_gb_set_dmg_palette` (12 RGB bytes) and `fb_gb_is_color`.
  - SNES: `fb_snes_cart_chip`.
  - New cores (Mulberry, Olive) implement v1.0 plus these. Strawberry and Crabapple stay v1.0.
- Shipped v1.1 (2026-10-05, TestFlight 0.2.0 build 20261005.2308): olive-ffi v0.2.0 and
  snes-ffi v0.2.0 alongside the v1.0 pair. Then 2026-10-06 (0.3.0, build 20261006.0219):
  snes-ffi v0.3.0. Then 2026-10-06 (0.4.0, build 20261007.0414, from `f5fed97`): gba-ffi
  v1.7.1, nes-ffi v0.12.1, olive-ffi v0.3.0 and snes-ffi v0.3.1. After that, on main only:
  nes-ffi v1.0.0. No ABI change; `fbcore.h` has 83 functions.
