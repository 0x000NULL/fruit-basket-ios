# Core ABI (v1.6)

This is the C ABI that every emulator core exposes to the iOS app. Strawberry implements it in
`GBA_Emulator/gba-ffi` with the prefix `fb_gba_`. Crabapple implements it in `crabapple/nes-ffi`
with the prefix `fb_nes_`. All function sets have the same shape, so Swift can wrap them in one
`FruitCore` protocol.

The Android twin (`fruit-basket-android`) links the same ABI and uses this document as its
source of truth too. See [WORKING-NOTES](WORKING-NOTES.md#the-android-twin).

**v1.1** (approved 2026-10-04) adds functions for Mulberry (SNES, `fb_snes_`) and Olive (Game
Boy / Game Boy Color, `fb_gb_`). It is purely additive: the shipped v1.0 cores (Strawberry,
Crabapple) don't change. See [v1.1 additions](#v11-additions).

**v1.2** (agreed 2026-10-07 with Pear) adds multi-screen frames, a
touch screen and a lid for Pear (Nintendo DS, `fb_pear_`). It is additive in the same way: the
v1.0 and v1.1 cores don't change. See [v1.2 additions](#v12-additions).

**v1.3** (agreed 2026-10-07 with Fig and Android) adds disc images read
through callbacks, disc swap, memory cards, analog pads and a 4:3 picture flag for Fig
(PlayStation, `fb_fig_`). Additive again. See [v1.3 additions](#v13-additions).

**v1.4** (frozen 2026-10-12 with Durian and Android) adds games made of
several files (zip sets, with a clone's parent), the machine and region, a calendar and the
arcade cabinet's settings for Durian (Neo Geo, `fb_durian_`). Additive again; Durian is the
first core in the app to link it (TestFlight 0.8.0). See [v1.4 additions](#v14-additions).

**v1.5** (frozen 2026-10-14 with Starfruit and Android) adds the N64's
C buttons as mask bits 17-20, the pak choice, the Expansion Pak and a game key for Starfruit
(Nintendo 64, `fb_starfruit_`). Additive again; Starfruit v1.0.0 links it (branch `starfruit`,
for the build after 0.9.0). See [v1.5 additions](#v15-additions).

**v1.6** (frozen 2026-10-14 with Kumquat and Android) adds UMD images
(ISO, CSO, CHD), a memory stick that is a host folder, a game key, a title and a core-less probe
for Kumquat (PlayStation Portable, `fb_kumquat_`). Additive again; Kumquat v1.0.0 is the first
core in the app to link it (branch `kumquat`). See [v1.6 additions](#v16-additions).

**Linked today (main, shipped in TestFlight 0.9.0; 0.8.0 shipped the first eleven, with Fig at
v1.0.0):**

| Core | Crate (repo) | Prefix | ABI | Pin |
|---|---|---|---|---|
| Strawberry (GBA) | `gba-ffi` (GBA_Emulator) | `fb_gba_` | 1.0 | v1.7.1 `064d643` |
| Crabapple (NES) | `nes-ffi` (crabapple) | `fb_nes_` | 1.0 | v1.0.0 `a1e3fab` |
| Olive (GB/GBC) | `olive-ffi` (olive) | `fb_gb_` | 1.1 | v0.3.0 `ac01397` |
| Mulberry (SNES) | `snes-ffi` (mulberry) | `fb_snes_` | 1.1 | v0.3.1 `fbb2790` |
| Pear (DS) | `pear-ffi` (pear) | `fb_pear_` | 1.2 | v1.0.0 `af9fb81` |
| Fig (PS1) | `fig-ffi` (fig) | `fb_fig_` | 1.3 | v1.0.1 `9d0f877` |
| Coconut (2600) | `coconut-ffi` (coconut) | `fb_coconut_` | 1.3 (4:3 flag and `set_axes` only) | v1.0.0 `52e57fb` |
| Kiwi (PC Engine) | `kiwi-ffi` (kiwi) | `fb_kiwi_` | 1.3 (v1.0 and v1.1 calls, plus two extras) | v1.0.0 `c5e4afd` |
| Cherry (SMS / GG) | `cherry-ffi` (cherry) | `fb_cherry_` | 1.3 (v1.0 and v1.1 calls, plus `create_named`) | v1.0.0 `1d5a162` |
| Durian (Neo Geo) | `durian-ffi` (durian) | `fb_durian_` | 1.4 | v1.0.0 `aba5862` |
| Plum (Genesis) | `plum-ffi` (plum) | `fb_plum_` | 1.3 (v1.0 and v1.1 calls and the 4:3 flag) | v1.0.0 `8731c2e` |
| Kumquat (PSP) | `kumquat-ffi` (kumquat) | `fb_kumquat_` | 1.6 | v1.0.0 `b82dc14` |
| Starfruit (N64) | `starfruit-ffi` (starfruit) | `fb_starfruit_` | 1.5 | v1.0.0 `d31cb51` (branch `starfruit`) |

`fbcore.h` declares 311 functions with Starfruit (278 with Kumquat, 250 with Plum, 230 with Durian, 202 with Cherry, 181 with Kiwi, 159 with Coconut, 138 before it, 106 before Fig, 83
before Pear). The release pins changed no signatures or
layouts.

## Crate layout

- **The FFI crates** (`gba-ffi`, `nes-ffi`, `olive-ffi`, `snes-ffi`, `pear-ffi`, `fig-ffi`, `coconut-ffi`, `kiwi-ffi`, `cherry-ffi`, `durian-ffi`, `plum-ffi`, `kumquat-ffi`) are `crate-type = ["rlib"]`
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
  crate present, olive-ffi else snes-ffi; then `fb_gb_*` and `fb_snes_*`; then a types-only run
  for the v1.2 shared types `FB_MAX_SCREENS`/`FbScreenRect`/`FbScreens` on the first v1.2 crate,
  pear-ffi; then `fb_pear_*`; then a types-only run for the v1.3 shared types
  `FB_DISPLAY_ASPECT_4_3`/`FbPadKind`/`FbFile` on the first v1.3 crate, fig-ffi; then `fb_fig_*`
  `fb_coconut_*`, `fb_kiwi_*`, `fb_cherry_*`, `fb_durian_*` with its own `FbDurianCab`, and
  `fb_plum_*`, `fb_kumquat_*` (v1.6; FbFile from fig-ffi),
  then `fbcore_*`, with the shared types excluded) and stitches
  `fbcore.h` together. A core missing from fbcore's
  dependencies is skipped, so any combination builds. `--check` fails if the committed header is
  stale.
- **Shared types are duplicated in Rust and must stay identical.** Both FFI crates define
  `#[repr(C)] enum FbStatus { Ok = 0, ErrArg, ErrRom, ErrBios, ErrState, ErrSave, ErrPanic }` and
  `#[repr(C)] struct FbInfo` with the six `u32` fields below, under exactly those Rust names.
  cbindgen renames the variants to `FB_OK`, `FB_ERR_*`. fbcore const-asserts that every crate
  agrees (`assert_v1_types!`, `assert_v1_1_types!` for `FbDisplay` and `FbDisplayFlags` in
  the v1.1 and v1.2 crates, and `assert_v1_2_types!` for the sizes and field offsets of
  `FbScreenRect` and `FbScreens`, and `assert_v1_3_types!` for the v1.3 types), so drift fails
  to compile. Coconut is v1.3 without `FbFile` or `FbPadKind`, so fbcore checks only its
  `FB_DISPLAY_ASPECT_4_3`; the header takes the v1.3 types from fig-ffi.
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
  v1.1 cores also export `fb_<x>_abi_minor()` returning `1`, v1.2 cores return `2`, v1.3 cores
  `3`, v1.4 cores `4`, v1.5 cores `5` and v1.6 cores `6`. A core without it is v1.0. The number
  names the newest revision whose calls the core carries, not every revision below it (Durian
  returns 4 with none of v1.2; Starfruit returns 5 with none of v1.2 or v1.4; Kumquat returns 6
  with none of v1.2, v1.4 or v1.5).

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
- DS (Pear) uses all twelve, with the same face positions; the core routes X and Y to the ARM7
  itself.
- Bits 12-16 (L2, R2, L3, R3, Analog) come with [v1.3](#v13-additions), and bits 17-20 (C-Up,
  C-Down, C-Left, C-Right; the N64) with [v1.5](#v15-additions). Cores that don't use them ignore
  them.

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

Kiwi adds two: `fb_kiwi_set_region(FbCore*, bool us)` (TurboGrafx-16 or PC Engine; the app takes
it from the file name) and `fb_kiwi_set_six_button(FbCore*, bool on)` (the Avenue Pad 6, a
per-game choice). Both are host inputs set before the first frame ([UI-SPEC](UI-SPEC.md) §16).
Cherry adds `fb_cherry_create_named(rom, len, const char* file_name, out)`: `create` with the
file name, whose extension picks the system and whose tags the region (UI-SPEC §17).

Durian adds one extra outside CORE-ABI: `fb_durian_set_name(const FbFile*, char* out, size_t
cap)`, core-less, which reads only a zip's central directory and returns the canonical set name
(as `game_id`), or "" for an unknown set. The apps use it to index each zip once and pass the
right parent ([v1.4](#v14-additions)). Its contract is §5 of Durian's `docs/ffi-v1.4.md`.

Plum has no extras: the core plugs a 6-button pad into both ports when the cart's header lists
one (a "6" at `$190`-`$19F`), and the apps read the same field to show its buttons (UI-SPEC §19).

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

## v1.2 additions

Agreed on 2026-10-07 between fruit-basket-ios and Pear (Nintendo DS, No. 10, `fb_pear_`);
Pear's copy is `docs/ffi-v1.2.md` in the pear repo (frozen at
`cb7fc57`, plus the "Threads" note from v0.1.1). The Android twin links pear-ffi directly
(fbandroid's macro has a `v1_2` arm that flattens `FbScreens` to `[u32; 21]`), so the Rust
names and `repr(C)` layouts below are binding. Any change from here is a new revision, agreed
the same way.

### Compatibility rule

As for v1.1: additive. No v1.0 or v1.1 signature, layout or meaning changes, and the other
cores stay where they are (`abi_minor` 0 or 1). A v1.2 core implements all of v1.0 and v1.1
(`display`, `frame_size`), plus the calls below, and its `abi_minor()` returns 2.

### What v1.0 and v1.1 mean for Pear

| Call | Pear |
|---|---|
| `create` | `bios` is ignored (HLE BIOS, synthesized firmware); pass NULL/0. An image the core refuses (a KEY1-encrypted secure area, a bad header CRC, or not a DS image) is `FB_ERR_ROM`; from v0.2.0 that includes an all-zero image |
| `FbInfo` | 256 × 384 (the stacked frame), `fps_num 16756991`, `fps_den 280095` (the ARM7 clock 33513982 Hz over 2130 × 263 cycles, reduced; ≈59.8261 Hz), 48000 Hz, 1 port |
| `framebuffer` | 256 × 384 RGBA8888, **top screen in rows 0–191, bottom screen in rows 192–383**, A = 255; the DS's 18-bit colour expanded to 8 bits per channel |
| input mask | port 0, all twelve bits |
| `FbDisplay` | base and max 256 × 384, `tv_par` 1/1, flags 0 (fixed size) |
| `frame_size` | always 256 × 384 |
| `audio_read` | 48 kHz stereo, resampled from the DS mixer (32768 Hz), exactly 48000 frames per emulated second |
| `sram_*` | the cartridge's backup chip (EEPROM / FLASH / FRAM); see rules a and b |
| `state_*` | Pear's own versioned format (`PEAR`, version, the cartridge's header CRC, the save chip's size, then the machine), about 5.5 MB. Another game's state, another version's or garbage is `FB_ERR_STATE` and changes nothing |

### Additions

```c
// One screen inside the framebuffer, in framebuffer pixels.
typedef struct FbScreenRect {
    uint32_t x, y, w, h;
    uint32_t touch;          // 1 if touches on this rect go to fb_<x>_set_touch, else 0
} FbScreenRect;              // 20 bytes

// The screens a frame holds: the generic multi-screen form, for Pear and any later fruit with
// more than one screen. Unused entries are zero.
#define FB_MAX_SCREENS 4
typedef struct FbScreens {
    uint32_t count;
    FbScreenRect screen[FB_MAX_SCREENS];
} FbScreens;                 // 84 bytes: 21 x uint32_t

uint32_t  fb_pear_abi_minor(void);                     // 2

// Constant for the core's lifetime. Pear: count 2,
//   screen[0] = {0,   0, 256, 192, 0}   top
//   screen[1] = {0, 192, 256, 192, 1}   bottom, the touch screen
FbScreens fb_pear_screens(const FbCore* core);

// The stylus on the touch screen, in that screen's own pixels (0..255, 0..191; the app
// subtracts the rect origin and divides by its scale). down=false lifts the pen (x, y ignored).
// A down position outside the screen also lifts it. Holds until the next call: the app sends
// a call per change, not per frame.
void      fb_pear_set_touch(FbCore* core, bool down, int32_t x, int32_t y);

// The hinge. closed=true is the lid shut: games that support it sleep; opening raises the
// ARM7's "screens unfolding" IRQ, which wakes them. A player action (e.g. a menu item), never
// automatic; backgrounding pauses emulation as for every core.
void      fb_pear_set_lid(FbCore* core, bool closed);
```

**Shared types.** `FbScreenRect` and `FbScreens` are defined in each v1.2 crate under exactly
these Rust names (`#[repr(C)]`, all `u32`, `screen: [FbScreenRect; 4]`), with a
`pub const FB_MAX_SCREENS: usize = 4`. `gen-header.sh` takes them from the first v1.2 crate
(`v12-types.toml`), and fbcore const-asserts their sizes and field offsets for every v1.2
crate. In Swift, `screen[4]` imports as a 4-tuple; `CoreScreen.list` reads the first `count`
entries.

### Rules

- **(a) The save size settles once.** A DS header doesn't give the save chip's size. The core
  settles it from the game's first read command or from a restored save, and `sram_size` is 0
  until then. **Once nonzero it never changes for the core's lifetime, including across reset
  and `state_load`.** The app re-reads `sram_size` on every flush instead of caching it.
  - **The one named exception (v1.5, Starfruit):** "512 may become 2048 once, bytes kept, never
    anything else". A probed 4 Kbit EEPROM that the game then addresses as 16 Kbit grows once,
    keeping its first 512 bytes. No other core and no other size change is allowed; the app's
    re-read on every flush already covers it.
- **(b) Restoring a save.** `sram_write` after create, before the first frame, accepts any
  standard size (512 B; 8, 32, 64, 128, 256, 512 KiB; 1, 8 MiB) and fixes the chip at that size,
  so **the app restores a save without waiting for `sram_size`**. Any other length is
  `FB_ERR_ARG` and leaves the chip unsized; the app boots without the save. Once sized, only a
  save of exactly that size is accepted (`FB_ERR_SAVE` otherwise). DeSmuME `.dsv` files are not
  parsed (no documented format description; Pear's clean-room rule), so they restore as
  `FB_ERR_ARG`.
- **(c) States carry the save chip's size and contents**, so Continue from `auto.state` is
  safe. A state saved before the chip was sized keeps the live chip; a state whose chip has a
  different settled size is `FB_ERR_STATE`, and the app falls back to the cold boot from the
  battery save.
- **(d) Touch and lid are host inputs**, like the `set_input` mask: `state_load` and `reset`
  keep the last values the app set, and the core re-applies them. A loaded state never leaves
  the pen down or the lid in a position the app doesn't show. There is no getter.
- **(e) Lid shut, same contracts.** `run_frame`, `framebuffer` and `audio_read` keep their
  contracts: a black frame (A = 255) and audio of the right length, so the apps need no special
  pacing.
- **(f)** Screen index order is stable, but apps select the touch screen by the `touch` flag,
  not by index.
- **Layouts stay in the app.** The core always draws the stacked frame; the app draws each rect
  wherever its layout wants ([UI-SPEC](UI-SPEC.md) §13) and maps touches back through the touch
  rect. The row stride is still `width * 4`, so each rect is a plain sub-rectangle of one
  texture.
- **Threads (from pear v0.1.1).** `run_frame` stays synchronous: everything a frame does is
  finished when it returns, and the core is still driven from one thread. Inside it, the 3D
  engine renders on up to four worker threads, which on Apple platforms ask for QoS
  user-interactive themselves. **The app's emulation thread must run at QoS user-interactive
  too**, or a frame can stall on an efficiency core (`EmulationLoop` sets it).
- **Not in v1.2:** mic, Guitar Grip, the GBA slot. Rumble, if it ever comes, is a generic
  `fb_<x>_` call that other cores could export too, not a DS-only one.

### Tests

pear-ffi ships (`pear-ffi/tests/abi.rs`): NULL safety, garbage images, the 48 kHz pace,
`info`/`display`/`frame_size`, struct sizes and offsets, `abi_minor() == 2`, `screens()` by the
touch flag, touch through Pear's `sysio` ROM (and lifting off-screen), the lid (black frame,
audio pace, hinge bit, picture back on opening), reset and state loads keeping buttons, pen,
lid and save, the save-size rules, the state round trip, and foreign or garbage states.

fbcore adds (`rust/fbcore/tests/golden.rs`, mirrored in `CoreTests.swift`): the golden,
**`pear-hello.nds` (Pear's MIT `tests/roms/hello`) after 60 frames with no input,
FNV-1a 64 = `c3f6e2006a48abcd`** over the whole 256 × 384 frame, with the screens and facts
above; and an 8 KiB save restoring before the size is known, while an odd size is refused.

## v1.3 additions

Agreed on 2026-10-07 between fruit-basket-ios, fruit-basket-android and Fig (PlayStation,
No. 4, `fb_fig_`). Fig's copy, `docs/ffi-v1.3.md` in the fig repo
(frozen 2026-10-07), is the full text; this section is the summary the apps work from. The
Rust names and `repr(C)` layouts are binding, and any change is a new revision.

### Compatibility rule

Additive, as before: no v1.0, v1.1 or v1.2 signature, layout or meaning changes, and the other
cores stay where they are. A v1.3 core implements all of v1.0 and v1.1, **none of v1.2** (one
screen, no touch, no lid), plus the calls below, and its `abi_minor()` returns 3. The calls are
named generically because Pomegranate (PS2) will need the same shapes.

### What v1.0 and v1.1 mean for Fig

| Call | Fig |
|---|---|
| `create` | a **PS-X EXE** in memory (homebrew, the golden), direct-booted, NTSC, with the drive empty. `bios` is ignored (HLE kernel); pass NULL/0. Anything else is `FB_ERR_ROM`. Discs use `create_disc` |
| `FbInfo` | 320 × 240 (PAL 288), NTSC `fps_num 645120`, `fps_den 10783` (≈59.8275 Hz; PAL 1411200/28103), 48000 Hz, **2 ports** |
| `FbDisplay` | base 320 × 240 (PAL 320 × 288), max 640 × 512, `tv_par` 1/1, flags `FB_DISPLAY_VARIABLE_SIZE \| FB_DISPLAY_ASPECT_4_3` |
| `frame_size` | 256, 320, 368, 512 or 640 wide; the display range's lines high, doubled in 480-line interlace; 1..512 |
| input mask | ports 0 and 1; bits 0-11 by **position** (A = Circle east, B = Cross south, X = Triangle north, Y = Square west, L/R = L1/R1), plus bits 12-16 |
| `audio_read` | 48 kHz stereo, paced by emulated cycles |
| `sram_*` | memory card 1: always 131072 bytes, in from create |
| `state_*` | Fig's own format (`FIG`, version, the disc's identity, the machine), about 3.3 MB. **No disc and no card contents.** Another game's, disc's or version's state, or garbage, is `FB_ERR_STATE` |

The region comes from the disc at `create_disc` and never changes; `set_disc` to a disc of the
other region is `FB_ERR_ROM`.

### Additions

```c
// In FbDisplay.flags: every frame fills a 4:3 picture, whatever its size. A constant, not an
// FbDisplayFlags variant (that enum comes from the first v1.1 crate).
#define FB_DISPLAY_ASPECT_4_3 (1u << 1)

// Input bits 12 L2, 13 R2, 14 L3, 15 R3, 16 Analog (the DualShock's mode button).

typedef enum FbPadKind { FB_PAD_NONE = 0, FB_PAD_DIGITAL = 1, FB_PAD_DUALSHOCK = 2 } FbPadKind;
void     fb_fig_set_pad(FbCore*, uint32_t port, uint32_t kind);   // default: port 0 DualShock (digital), port 1 none
void     fb_fig_set_axes(FbCore*, uint32_t port, const int16_t* axes, uint32_t count); // LX, LY, RX, RY; Y positive down
bool     fb_fig_pad_analog(const FbCore*, uint32_t port);          // the analog LED; the game can switch it
void     fb_fig_rumble(const FbCore*, uint32_t port, uint8_t out[2]); // small 0/255, large 0-255

typedef struct FbFile {
    const char* name;   // the file name as a cue's FILE line names it, no directories
    uint64_t    size;
    void*       ctx;
    int64_t   (*read)(void* ctx, uint64_t offset, uint8_t* buf, size_t len); // pure; len, less at EOF, <0 on error
} FbFile;               // 32 bytes on 64-bit
FbCore*  fb_fig_create_disc(const FbFile* files, size_t count, FbStatus* out);
FbStatus fb_fig_set_disc(FbCore*, const FbFile* files, size_t count); // count 0 opens the lid
size_t   fb_fig_disc_id(const FbCore*, char* out, size_t cap);        // snprintf style; "" for an EXE

size_t   fb_fig_card_size(const FbCore*, uint32_t slot);   // slot 0 is sram_*
size_t   fb_fig_card_read(const FbCore*, uint32_t slot, uint8_t* out, size_t cap);
FbStatus fb_fig_card_write(FbCore*, uint32_t slot, const uint8_t* data, size_t len); // exactly 131072
bool     fb_fig_card_dirty(const FbCore*, uint32_t slot);
void     fb_fig_card_insert(FbCore*, uint32_t slot, bool inserted); // default: 0 in, 1 out
```

**Shared types.** `FbFile` (fields in that order, `read: Option<unsafe extern "C" fn(...)>`),
`FbPadKind` and `FB_DISPLAY_ASPECT_4_3: u32 = 2` are defined in each v1.3 crate under these
names. `gen-header.sh` takes them from the first v1.3 crate (`v13-types.toml`, which renames
the variants `FB_PAD_*`), and fbcore's `assert_v1_3_types!` checks the constant, the enum's size
and values, and `FbFile`'s size, field offsets and `read` type.

### Rules

- **The 4:3 flag wins** over v1.1's size heuristics: the app draws every frame into the 4:3
  rectangle of the base size and never halves a frame it judges hi-res. "Integer · N×" is N
  times the base height ([UI-SPEC](UI-SPEC.md) §14).
- **Files and callbacks.** The array and names live only for the call; `ctx` and `read` stay
  valid until destroy or a `set_disc` that replaces the disc returns. Reads come only from
  inside a `fb_fig_` call, on its thread. On `FB_ERR_ROM` the core keeps nothing from that
  call. A read error is a disc error to the game, never a crash. The iOS app serves `read` with
  `pread` on an fd per file (`DiscFiles`).
- **Swapping.** With the lid closed, `set_disc` holds it open for 60 emulated frames, then
  closes it on the new disc. A swap made from Pause completes after resume. A refused disc
  changes nothing.
- **Cards** take exactly 131072 bytes at any time. Before the first frame that's the boot
  restore; after it, a card swap.
- **What a card slot is, per core.** On Fig, slot 0 is memory card 1, the same bytes as
  `sram_*`, and slot 1 is card 2. On Starfruit ([v1.5](#v15-additions)) **slot = port** (0-3):
  each controller's 32 KiB Controller Pak, and **slot 0 is not `sram_*`** (the cartridge's save
  chip is only ever `sram_*`). Apps go by the core, never assume Fig's mapping.
- **States hold the machine only.** `state_load` keeps the disc and the cards. A state loads
  only with its own disc in, so apps keep states per `disc_id`. A card that differs from the one
  the state was made with is flagged as new to the game, never rolled back.
- **Host inputs** (pad kinds, axes, buttons, card insertion) survive `reset` and `state_load`,
  as v1.2 rule (d).

### Tests

fig-ffi ships `fig-ffi/tests/abi.rs` (the list is in Fig's doc). fbcore adds
(`rust/fbcore/tests/golden.rs`, mirrored in `CoreTests.swift`):
- **`fig-hello.exe` (Fig's MIT `hello.exe`) after 60 frames with no input: FNV-1a 64 =
  `be9af558b854715b`**, with the facts above;
- **the test disc** (`fig-test-disc.cue` and two bins, MPL-2.0/MIT, NOTICE beside it) through
  `create_disc` and a read callback, to the same frame, with `disc_id` "HELLO.EXE";
- the audio pace and the state round trip.

Each file's FNV-1a 64 is pinned in golden.rs and its sha256 in `test-roms/README.md`.

## v1.4 additions

Frozen on 2026-10-12 at durian `05d9419`, agreed between fruit-basket-ios, fruit-basket-android
and Durian (Neo Geo MVS/AES, No. 21, `fb_durian_`). Durian's copy,
`docs/ffi-v1.4.md` in the durian repo (`9c30a37`), is the full text; this section is the summary
the apps work from. First core: durian-ffi at `3ac8632` (`abi_minor` 4). The Rust names and
`repr(C)` layouts are binding, and any change is a new revision.

### Compatibility rule

Additive, as before: no v1.0-v1.3 signature, layout or meaning changes, and the other cores stay
where they are. A v1.4 core implements all of v1.0 and v1.1, **none of v1.2**, and of v1.3 the
`FB_DISPLAY_ASPECT_4_3` flag, input bits 12-16 and the `FbFile` type, plus the calls below. Its
`abi_minor()` returns 4. `create_files` is named generically because a later fruit whose game is
a set of files (another arcade board) needs the same shape; the other calls are Durian's.

### What v1.0, v1.1 and v1.3 mean for Durian

| Call | Durian |
|---|---|
| `create` | a **`.neo`** in memory (Durian's own test programs, the golden, NeoSD conversions). `bios` is ignored (HLE BIOS only; the ABI never takes a BIOS); pass NULL/0. Anything else is `FB_ERR_ROM`, 4096 zero bytes included. Zip sets use `create_files` |
| `FbInfo` | 304 × 224 (the middle 304 of the LSPC's 320 columns), `fps_num 15625`, `fps_den 264` (≈59.1856 Hz), 48000 Hz, **2 ports** |
| `FbDisplay` | base = max = 304 × 224, `tv_par` 56/57 (so a v1.1 app that ignores the v1.3 flag still shows 4:3), flags `FB_DISPLAY_ASPECT_4_3` (fixed size) |
| `frame_size` | always 304 × 224 |
| input mask | ports 0 and 1 (player and coin slot 1 and 2), by **position**: A (east) = Neo Geo B, B (south) = A, X (north) = D, Y (west) = C, Select, Start, the D-pad, **L = COIN**, **L3 (bit 14) = SERVICE**. An AES ignores COIN, an MVS ignores Select; bits 8, 12, 13, 15 and 16 are ignored |
| `audio_read` | 48 kHz stereo, resampled from the YM2610 mix, paced by emulated cycles |
| `sram_*` | always **67584 bytes**: the 2 KiB memory card, then the MVS's 64 KiB backup RAM, exactly the desktop's `<set>.sav`. `sram_write` takes exactly that size, after create and before the first frame |
| `state_*` | Durian's format (`DURN`, version, the cart's identity, the machine), about **285 KB: no cart ROM and no memory card**. The backup RAM loads with the state; the card never rolls back. Another game's, version's or garbage state is `FB_ERR_STATE` |
| `reset` | a power-on with the same cart; the save, the buttons and the v1.4 settings stay, and the power-on applies the settings |

### Additions

```c
// Games made of several files. files[0] is the game: a zip set or a .neo (by content, never by
// name). files[1..] are only candidates for its parent; the core uses at most one and ignores
// the rest. NULL files, count 0 or an FbFile with a NULL read is FB_ERR_ARG. NULL and
// FB_ERR_ROM for: not a zip or .neo, a damaged zip, an unknown zip with no P ROM, a protected
// set (CMC, PCM2, SMA, PVC), a missing chip (a clone whose parent isn't among the candidates),
// a CRC mismatch, the BIOS set (neogeo.zip), or a cart over the 96 MB budget.
FbCore*  fb_<x>_create_files(const FbFile* files, size_t count, FbStatus* out);

// Core-less. The set name of the parent a zip needs ("mslug" for a clone of Metal Slug), so the
// app can flag a missing parent first. "" when the zip needs no other file (not a clone, an
// unknown set, or a merged clone that holds every chip). Reads only the central directory.
// snprintf style; 0 for a NULL file or a non-zip.
size_t   fb_durian_parent_set(const FbFile* file, char* out, size_t cap);

size_t   fb_durian_title(const FbCore* core, char* out, size_t cap);    // the set database's title, or the .neo header's; UTF-8, snprintf style
size_t   fb_durian_game_id(const FbCore* core, char* out, size_t cap);  // what apps key saves and states on; snprintf style

// The machine: system 0 = MVS (arcade), 1 = AES (home); region 0 = Japan, 1 = USA, 2 = Europe.
// Default MVS, USA. A power-on setting: before the first run_frame it applies at once, after
// that at the next reset. An unknown value is FB_ERR_ARG and changes nothing.
FbStatus fb_durian_set_machine(FbCore* core, uint32_t system, uint32_t region);

// The MVS calendar (uPD4990A), set to local time; same contract as fb_gba_set_rtc and
// fb_gb_set_rtc (after create and after every state_load). Does nothing on an AES.
void     fb_durian_set_rtc(FbCore* core, int64_t local_unix_secs);

typedef struct FbDurianCab {
    uint32_t free_play;     // 1: START needs no credit
    uint32_t coins[2];      // coins for a credit, slot 1 and slot 2 (1-9)
    uint32_t credits[2];    // credits those coins buy (1-9)
    uint32_t demo_sound;    // 1: games play sound in their attract demo
} FbDurianCab;              // 24 bytes
// The operator's settings, written into the backup RAM before the boot reads it. Default: no
// free play, slot 1 one coin one credit, slot 2 one coin two credits, demo sound on. A power-on
// setting, as set_machine. Out of range is FB_ERR_ARG and changes nothing. On an AES only
// free_play has an effect.
FbStatus fb_durian_set_cab(FbCore* core, const FbDurianCab* cab);
```

**Shared types.** `FbFile` is v1.3's, defined in durian-ffi under the same name and layout, so
`assert_v1_3_types!` covers it. `FbDurianCab` is Durian's own (fbcore asserts its 24 bytes when
it links durian-ffi).

### Rules

- **FbFile in v1.4 is stricter than v1.3's discs.** Every read happens on the calling thread,
  inside `create_files` or `parent_set`. Nothing is retained (not the array, the names, the ctx
  or the read function): when the call returns, the app may close every file. On any failure the
  core holds nothing. A read error or short read is a damaged file, `FB_ERR_ROM`, never a crash.
- **The game and its parent are found by CRC, never by file name.** The game is the set that
  files[0]'s member CRCs (from the central directory) identify. A clone's parent is the first
  candidate whose CRCs hold the missing chips, so a renamed parent ("Metal Slug 2.zip",
  "MSLUG.ZIP") still works. **An unused candidate has only its central directory read, never its
  chips**, so an app may pass `[game, the named parent if found, every other Neo Geo zip]`. A
  game that needs no parent reads no candidate. Where a name is compared at all (a tie between
  sets, and the BIOS set), it is ASCII case-insensitive, without directories or ".zip", and an
  import-rename suffix (" 2", " (2)", "-2") is ignored. An unknown zip is assembled from its chip
  names (homebrew) and never uses a parent.
- **`game_id`** is ASCII `[a-z0-9_-]`, at most 32 bytes, stable across runs and devices. For a
  known set it is the **canonical set name, never the file name** ("mslug", even from "Metal
  Slug (1996).zip"), so the app's save must be named `<game_id>.sav` to match the desktop's
  `<set>.sav`. Anything else (a `.neo`, a homebrew zip) is `neo-<NGH, 4 hex>-<FNV-1a 32 of the P
  ROM, 8 hex>`, e.g. "neo-0999-eb6fa13e". Apps key states on it, as Fig's on `disc_id`.
- **The budget.** A cart over 96 MB is refused before anything is allocated (from the database's
  sizes, or the central directory's for an unknown zip). Every unencrypted commercial cart fits
  (the largest, KOF '96, is about 45 MB). The peak during `create_files` is the cart, one chip
  and a 64 KiB window, and everything but the cart is freed before it returns. The core's own
  use beyond the cart is about 2 MB.
- **(a) Power-on settings** (`set_machine`, `set_cab`) survive `reset` and `state_load`. A
  loaded state runs as the machine it was made on until the next reset brings the app's
  settings back.
- **(b) Host inputs** (the mask) survive `reset` and `state_load`, as v1.2 rule (d).
- **(c) States never roll the memory card back**; the backup RAM loads with the state.
- **(d) The ABI never takes a BIOS.** The BIOS set is refused by name, member names and CRC.
- **Telling a Neo Geo zip apart** in an app's library: a zip with a P-ROM member name (`*.p1`,
  `*.sp2`, `*.ep1`, `*-p1.*`) is a Neo Geo set. Keep it whole (never offer its members), and
  skip `neogeo.zip`.
- **Not in v1.4:** the soft DIPs (per-game settings menus), the memory card as its own slot, the
  second player's controller kind.

### Decisions (2026-10-12)

- **The apps' default machine is MVS, USA**, as the desktop.
- **Free play is off by default**, and a per-game toggle in the apps (`set_cab`).
- **Zip sets go through `FbFile`**: nothing has to fit in memory twice,
  and it covers clones.

### Tests

durian-ffi ships `durian-ffi/tests/abi.rs` and `tests/files.rs` (the list is in Durian's doc).
The goldens are the FNV-1a 64 of the 304 × 224 × 4 frame after 60 frames with no input, with the
defaults (MVS, USA). The release assets, each with a `.sha256`:

| Asset | Through | `game_id` | Golden |
|---|---|---|---|
| `durian-hello.neo` (Durian's MIT `hello.neo`) | `create` | `neo-0999-eb6fa13e` | `fef1117855f638ce` |
| `durian-hello.zip` (set `durianhello`) | `create_files` | `durianhello` | `fef1117855f638ce` |
| `durian-helloc.zip` (clone `durianhelloc`, parent `durianhello`) | `create_files`, with `durian-hello.zip` as `files[1]` | `durianhelloc` | `b2801006ca10cdde` |

(The clone's golden and the `.neo`'s `game_id` were pinned after the freeze, at durian
`57e4757`.) When Durian is pinned, fbcore adds the three in `rust/fbcore/tests/golden.rs`,
mirrored in `CoreTests.swift`, with `parent_set` "durianhello" for the clone and the clone alone
refused.

## v1.5 additions

Frozen on 2026-10-14 at starfruit `3736e11`, agreed between fruit-basket-ios, fruit-basket-android
and Starfruit (Nintendo 64, No. 5, `fb_starfruit_`); Android agreed to
the iOS review's amendments and added no ABI changes. Starfruit's copy, `docs/ffi-v1.5.md` in the
starfruit repo, is the full text; this section is the summary the apps work from. No core in the
app linked v1.5 until starfruit-ffi v1.0.0 (`d31cb51`, branch `starfruit`); it was added as
"Adding a core" in [RELEASING](RELEASING.md#adding-a-core) says. The Rust names are binding, and any change is a new
revision.

### Compatibility rule

Additive, as before: no v1.0-v1.4 signature, layout or meaning changes, and the other cores stay
where they are. Starfruit implements all of v1.0 and v1.1, **none of v1.2** (one screen, no touch,
no lid), **none of v1.4** (a cartridge is one file), and of v1.3 the `FB_DISPLAY_ASPECT_4_3` flag,
input bits 12-16, `set_pad`, `set_axes`, `pad_analog`, `rumble` and the `card_*` calls (for the
Controller Pak), plus the calls below. Its `abi_minor()` returns 5.

### What v1.0, v1.1 and v1.3 mean for Starfruit

| Call | Starfruit |
|---|---|
| `create` | a cartridge image in memory: `.z64`, `.v64` or `.n64`, the byte order taken from the first word (unzipping is the app's job). `bios` is ignored (HLE boot, no PIF ROM ever); pass NULL/0. Anything else is `FB_ERR_ROM`, 4096 zero bytes included. The Expansion Pak is in unless `set_expansion` says otherwise |
| `FbInfo` | 320 × 240 (PAL 288). NTSC `fps_num 2863636`, `fps_den 47775` (≈59.94 Hz); PAL `1418758 / 28375` (≈50.0003 Hz); MPAL `48628316 / 812175`. 48000 Hz. **4 ports** |
| `FbDisplay` | base 320 × 240 (PAL 288), max 640 × 576, `tv_par` 1/1, flags `FB_DISPLAY_VARIABLE_SIZE \| FB_DISPLAY_ASPECT_4_3`: every frame fills 4:3 |
| `frame_size` | the VI window as the game programs it: 256-640 wide, 1-576 high |
| `framebuffer` | RGBA8888 of that window. The pointer never moves (allocated at max) |
| input mask | ports 0-3, **by position**: B (south, bit 1) = N64 **A**; Y (west, bit 11) = N64 **B**; Start; the D-pad; R = **R**; L = **L**; L2 (bit 12) = **Z**; bits 17-20 = the **C buttons**. Select, A, X and bits 13-16 are ignored |
| `set_axes` | LX, LY = **the stick** (Y positive down, scaled to ±80 counts, no dead zone: that's the app's). RX, RY press the **C buttons** past half deflection, **OR'd** with mask bits 17-20 |
| `set_pad` | `FB_PAD_NONE` unplugs the controller; any other kind plugs in a standard N64 controller. Default: port 0 in, 1-3 out |
| `pad_analog` | true for a plugged-in controller (the stick is always analog) |
| `rumble` | `out[0]` (small) 255 while that port's Rumble Pak motor runs, else 0; `out[1]` always 0 |
| `card_*` | **slot = port** (0-3): that controller's **Controller Pak**, exactly 32768 bytes. **Slot 0 is not `sram_*`** (unlike Fig). `card_insert(slot, true)` = `set_pak(slot, 1)`; `false` removes only a Controller Pak. `card_size`/`read`/`write`/`dirty` address the 32 KiB **whether or not it is plugged in**, so the app saves and restores the `.mpk` without inserting it. Default: none |
| `audio_read` | 48 kHz stereo resampled from the AI, exactly 48000 frames per emulated second |
| `sram_*` | the **cartridge's save chip**: 512 or 2048 (EEPROM), 32768 (SRAM), 131072 (FlashRAM). Pear rules (a) and (b), with the **named exception to (a)**: 512 may become 2048 once, bytes kept. `sram_size` is 0 until the chip settles. Before the first frame `sram_write` accepts those four sizes and fixes the chip (any other is `FB_ERR_ARG`); once fixed, only that size (`FB_ERR_SAVE` otherwise). The app re-reads `sram_size` on every flush |
| `state_*` | Starfruit's own format (`STFR`, version, the cartridge's identity, the RDRAM size, the machine). **No save chip and no Controller Paks**: a load keeps the live ones and never rolls a save back. Another game's or version's state, or garbage, is `FB_ERR_STATE` and changes nothing. A state of the other RDRAM size loads (`set_expansion`) |
| `reset` | a power-on with the same cartridge; the save chip, the paks and the host inputs stay |

### Additions

```c
// Mask bits 17-20: C-Up, C-Down, C-Left, C-Right. A C button is pressed when its bit is set OR
// RX/RY is past half deflection its way. Every shipped core ignores bits above 16.

// The pak in a controller's one slot: 0 none, 1 Controller Pak, 2 Rumble Pak (never both).
// A host input. Default: none in every port. A port above 3 or an unknown kind does nothing.
void     fb_starfruit_set_pak(FbCore* core, uint32_t port, uint32_t kind);

// The Expansion Pak (8 MB RDRAM; off = 4 MB). Default on. A Durian-style power-on setting:
// before the first run_frame it applies at once, after that at the next reset. NULL core:
// FB_ERR_ARG.
FbStatus fb_starfruit_set_expansion(FbCore* core, bool on);

// What apps key saves and states on: the desktop's save stem. snprintf style, as Durian's
// game_id (full length returned, at most cap-1 bytes and a NUL, NULL/0 measures, NULL core 0).
size_t   fb_starfruit_game_id(const FbCore* core, char* out, size_t cap);
```

No new shared types: v1.5 uses v1.3's `FbPadKind` and the `card_*` shapes.

### Rules

- **(a) Paks.** `card_insert(slot, false)` over a Rumble Pak is a no-op. The Controller Pak's
  32 KiB survive a switch to the Rumble Pak and back. A pak changed mid-game reads to the game as
  a pak swap (a newly inserted Controller Pak reports status 3).
- **(b) The Expansion Pak.** The setting survives `reset` and `state_load`. **A loaded state runs
  at its own RDRAM size until the next reset**, which brings the setting back (as Durian's
  rule (a)).
- **(c) `game_id`** is ASCII `[a-z0-9_-]`, at most 32 bytes, stable across runs, devices and byte
  orders, read from the big-endian header (game code at 3Bh-3Eh, CRC1 at 10h, CRC2 at 14h):
  - all four game-code bytes ASCII letters or digits: `<game code, lower case>-<CRC1, 8 hex>`,
    e.g. Super Mario 64 → "nsme-635a2bff" (21 bytes);
  - otherwise (homebrew, blank or odd codes): `n64-<CRC1, 8 hex><CRC2, 8 hex>` (20 bytes);
  - **clarified at implementation 2026-10-14:** when CRC1 and CRC2 are **both zero** (libdragon
    homebrew has a blank game code and zero CRC words), `n64-<FNV-1a 64 of the whole big-endian
    image, 16 hex>`, still 20 bytes, the same charset and the same for every byte order.
    `hello.z64` → "n64-2db94bd5470db650", `audiotest.z64` → "n64-c7aa04c2136a900e". Commercial
    carts and homebrew with real CRCs are unchanged.

  The app names its save `<game_id>.sav` and keys states on it; the desktop's saves are
  `<game_id>.eep` / `.sra` / `.fla` and its Controller Paks `<game_id>.mpk`, `<game_id>.p2.mpk`
  .. `.p4.mpk`, so saves move between platforms.
- **(d) Host inputs** (the masks, axes, pad kinds, the pak choice, Controller Pak insertion)
  survive `reset` and `state_load`, as v1.2 rule (d).
- **(e) No JIT on mobile.** The iOS and Android builds never enable a JIT or any runtime-generated
  code; the interpreter (with M8's cached interpreter, which predecodes into data) is the mobile
  engine. Speed on device is checked on the A18 bench (by hand, or a shippable homebrew
  stress ROM).

### Tests

starfruit-ffi ships `starfruit-ffi/tests/abi.rs` (the list is in Starfruit's doc). The golden:
**`hello.z64` (Starfruit's MIT `tests/roms`) after 60 frames with no input: 320 × 237, FNV-1a 64
= `d48b21527211f159`** (pinned at starfruit `9b9a414`), `game_id` "n64-2db94bd5470db650"
(rule (c)). The golden assumes the **default Expansion Pak (8 MiB)**: at 4 MiB `hello.z64` draws
differently, because libdragon sizes its heap from RDRAM, so fbcore's golden never calls
`set_expansion`. When Starfruit is pinned, fbcore adds it in `rust/fbcore/tests/golden.rs`,
mirrored in `CoreTests.swift`, with the `game_id`.

## v1.6 additions

Frozen on 2026-10-14 at kumquat `932c9b4`, agreed between fruit-basket-ios, fruit-basket-android
and Kumquat (PlayStation Portable, No. 14, `fb_kumquat_`), with both
apps' review amendments folded in. Kumquat's copy, `docs/ffi-v1.6.md` in the kumquat repo, is the
full text; this section is the summary the apps work from. kumquat-ffi v1.0.0 (`b82dc14`) is
the first linked v1.6 core (branch `kumquat`).
The Rust names are binding, and any change is a new revision.

### Compatibility rule

Additive, as before: no v1.0-v1.5 signature, layout or meaning changes, and the other cores stay
where they are. Kumquat implements all of v1.0 and v1.1, **none of v1.2** (one screen, no touch,
no lid), **none of v1.4** (a game is one image), **none of v1.5** (no C buttons, paks or
expansion), and of v1.3 the `FbFile` type with **v1.3's disc rules** (the callbacks stay valid
until `destroy`) and `set_axes`, plus the calls below. Its `abi_minor()` returns 6.

### What v1.0, v1.1 and v1.3 mean for Kumquat

| Call | Kumquat |
|---|---|
| `create` | an executable in memory: a DRM-free **PBP** (`EBOOT.PBP`) or a bare **ELF/PRX** (homebrew, the golden). `bios` is ignored (every module is HLE'd, no firmware ever); pass NULL/0. Anything else is `FB_ERR_ROM`, an encrypted executable (`~PSP`) included. UMD images use `create_disc` |
| `FbInfo` | **480 × 272**, `fps_num 2997`, `fps_den 50` (59.94 Hz), 48000 Hz, **1 port** |
| `FbDisplay` | base = max = 480 × 272, `tv_par` 1/1, flags 0 (fixed size, no 4:3 flag) |
| `frame_size` | always 480 × 272 |
| `framebuffer` | RGBA8888 of the display buffer the game set, A = 255. The pointer never moves |
| input mask | port 0, **by position**: A (east, bit 0) = **Circle**, B (south, 1) = **Cross**, X (north, 10) = **Triangle**, Y (west, 11) = **Square**; Select, Start, the D-pad, R, L. Bits 12-20 are ignored. Cross confirms, so the app's "B = confirm" holds |
| `set_axes` | LX, LY = **the nub** (Y positive down, mapped to 0..255 with 128 at rest, no dead zone: that's the app's). RX, RY ignored. Port 0 only |
| `audio_read` | 48 kHz stereo, resampled from the PSP's 44.1 kHz mix, paced by emulated time |
| `sram_*` | **size 0**: games save to the memory stick, never to a blob. `sram_write` is `FB_ERR_SAVE`, `sram_dirty` false |
| `state_*` | Kumquat's own format, about **36 MB** uncompressed (32 MB of RAM; the app may compress the buffer). Rule (b) |
| `reset` | a power-on with the same game; the stick folder and the host inputs stay |

### Additions

```c
// A UMD image: files[0] is an ISO, a CSO (CISO v1) or a CHD, told by content, never by name;
// count above 1 ignores the rest. v1.3's shape and rules: the array and names live only for the
// call, ctx and read stay valid until destroy, reads happen only inside fb_kumquat_ calls on
// their thread, a read error is a disc error to the game. NULL and FB_ERR_ROM for: not an
// image, a damaged image, no PSP_GAME, or an encrypted-only boot executable. No disc swap.
FbCore*  fb_kumquat_create_disc(const FbFile* files, size_t count, FbStatus* out);

// The host folder that IS ms0:/ (rule (a)). NULL or "" = no stick (the default). A Durian-style
// power-on setting: before the first run_frame it applies at once, after that at the next reset;
// it survives reset and state_load. A folder that does not exist is FB_ERR_ARG and changes
// nothing. NULL core: FB_ERR_ARG.
FbStatus fb_kumquat_set_memstick(FbCore* core, const char* dir_utf8);

// The successful writes the game made to the stick since create (each write call, file created,
// truncated, renamed or deleted, directory made or removed, savedata request that changed it).
// Monotonic: never reset by reset, state_load or set_memstick. When it changes, the app may back
// up or sync the folder (sram_dirty for a directory). NULL core: 0.
uint64_t fb_kumquat_memstick_writes(const FbCore* core);

// snprintf style, as Durian's (full length returned, out may be NULL when cap is 0).
size_t   fb_kumquat_game_id(const FbCore* core, char* out, size_t cap); // rule (c)
size_t   fb_kumquat_title(const FbCore* core, char* out, size_t cap);   // PARAM.SFO TITLE, UTF-8

// Core-less, for the library. Reads only the image's or the PBP's PARAM.SFO and writes game_id
// and title as above. FB_OK; FB_ERR_ROM for anything create_disc / create would refuse except
// an encrypted executable (*encrypted = true: list it as unplayable); FB_ERR_ARG for a NULL
// file. id and title may be NULL when their cap is 0; encrypted may be NULL. Every read happens
// inside the call and nothing is retained (v1.4's stricter FbFile rule).
FbStatus fb_kumquat_probe(const FbFile* file, char* id, size_t id_cap,
                          char* title, size_t title_cap, bool* encrypted);
```

No new shared types: v1.6 uses v1.3's `FbFile`. CHD is read by the `chd` 0.3.4 crate, pure Rust
(flate2 on `zlib-rs` and `miniz_oxide`), with no `-sys` crate or `cc` step, so nothing in
`libfbcore.a` is duplicated.

### Rules

- **(a) The memory stick is a directory.** A real path in the app's own storage, never a
  callback VFS, SAF or a security-scoped URL: iOS uses **`Documents/Kumquat/ms0`** (visible in
  Files), Android `filesDir/Kumquat/ms0`. **One folder for every PSP game**, laid out as a real
  stick (`PSP/SAVEDATA/<game id><save name>/` with `PARAM.SFO`, `ICON0.PNG` and the data files),
  so it copies between the desktop, the apps and a PSP. Saves need no app-side key.
  - **Case-insensitive paths.** Each path component matches existing entries ignoring ASCII
    case (FAT's rule; APFS on iOS is case-sensitive); new names keep the game's spelling; of two
    entries that differ only in case, the first in byte-wise order wins.
  - **Containment.** `..` collapses at the stick's root, and the real location of every existing
    part of a path (symlinks included) must lie inside the folder's real location; anything else
    is the PSP's permission error. The core never touches anything outside the folder.
  - **Quiet between calls.** Every write reaches the OS before the `fb_kumquat_` call that made
    it returns (no user-space buffer across calls), so the app may read or copy the folder
    whenever no call is running. No flush call.
  - **A live stick.** A change to the folder made outside the core while it has the folder set,
    whether by the app, the Files app or a sync, never crashes the core and never makes it write
    outside the folder. The game sees either the old or the new contents of each file, and a file
    it already has open may keep the old one. The game is guaranteed to see the change only after
    the next reset (or a new create).
  - **Host errors** reach the game as a fixed PSP code, never the host's own number and never a
    panic: ENOENT `0x80010002`, EEXIST `0x80010011`, ENOTDIR `0x80010014`, EISDIR
    `0x80010015`, ENOSPC `0x8001001C`, EACCES `0x8001000D` (also a path that would leave the
    folder), ENOTEMPTY `0x8001005A`, ENAMETOOLONG `0x8001005B` (also any component over 255
    bytes), anything else EIO `0x80010005`. The savedata utility gives its own access error.
  - **Free space** reports min(host free space, `MS_FREE_CAP` = 1 GiB) in 32 KiB clusters, so
    no old game overflows a 32-bit count; 1 GiB if the host cannot say.
  - **Stray files.** Directories under `PSP/SAVEDATA` that are not a valid save are skipped or
    reported to the game as damaged data, never a crash.
- **(b) States.** A `KMQF` header (state version, u32 LE), then a length-prefixed ASCII
  **identity** `<game_id> <exe> <disc_version>` (`<exe>` the FNV-1a 64 of the boot executable,
  16 hex; `<disc_version>` the PARAM.SFO's `DISC_VERSION`, "" if none), then the core's `KQST`
  state. Another identity (another game, version, patch or homebrew build), another state version
  or garbage is `FB_ERR_STATE` and changes nothing.
  - **No UMD and no memory stick** in a state: a load keeps the live ones and never rolls a save
    back.
  - **No host paths.** Files the game had open are recorded relative to `ms0:/` (the iOS
    container path changes across reinstalls and restores) and reopened under the folder the
    core has at load time; one that has gone fails the load with `FB_ERR_STATE`.
  - 36 MB is over the 32 MB rewind budget, so rewind for Kumquat needs compressed snapshots or is
    off (Android's choice; iOS decides when Kumquat lands).
- **(c) `game_id`** is ASCII `[a-z0-9_-]`, at most 32 bytes, stable across runs and devices:
  - the PARAM.SFO's `DISC_ID`, lower case, when it is 4 letters and 5 digits and not pspsdk's
    default `UCJS10041`: Lumines → "ulus10002", Patapon → "ucus98711";
  - otherwise `psp-<FNV-1a 64 of the boot executable, 16 hex>` (20 bytes).
  - **No `DISC_VERSION` suffix:** a game's states keep one key across its updates; a state from
    another version is refused by the identity (rule (b)).

  The app keys states on it.
- **(d) Host inputs** (the mask and the axes) survive `reset` and `state_load`, as v1.2 rule (d).
- **(e) No JIT on mobile**, as v1.5 rule (e): the interpreter, with the cached interpreter
  (which predecodes into data), is the engine on both apps.
- **Not in v1.6:** the network (ad hoc, infrastructure), the camera, GPS and other accessories,
  the PSP Go's second stick, a UMD swap, the video and music utilities.

### Tests

kumquat-ffi ships `kumquat-ffi/tests/abi.rs` plus the core's I/O tests (the list is in Kumquat's
doc), on Windows and on a case-sensitive Linux leg. The golden: **`hello.pbp` (Kumquat's MIT
`tests/roms/bin`) through `create`, after 60 frames with no input: 480 × 272, FNV-1a 64 =
`4ffb41d17f9702b5`**, `game_id` "psp-06494e2a2f2d5d8a" (its PARAM.SFO carries pspsdk's default
`DISC_ID`, so rule (c) hashes the executable). When Kumquat is pinned, fbcore adds it in
`rust/fbcore/tests/golden.rs`, mirrored in `CoreTests.swift`, with the `game_id`.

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
- **v1.2** (2026-10-07, agreed with Pear; additive, no change for v1.0
  or v1.1 cores): `FbScreenRect`, `FbScreens`, `FB_MAX_SCREENS`, `fb_<x>_screens`,
  `fb_<x>_set_touch` and `fb_<x>_set_lid`; `abi_minor()` returns 2; rules a-f on save size,
  save restore, states, host inputs, the lid and the touch flag. First core: pear-ffi v0.1.1
  (`bdeb233`); `fbcore.h` has 106 functions.
- Shipped v1.2 (2026-10-07, TestFlight 0.5.0 build 20261007.2302, from `78f16f3`): pear-ffi
  v0.1.1 alongside the four earlier cores (nes-ffi now v1.0.0).
- pear-ffi v0.2.0 (2026-10-07, `0610ea7`): `create` validates the header (4096 zero bytes are
  now `FB_ERR_ROM`). No ABI change; `fbcore.h` and the golden unchanged.
- **v1.3** (2026-10-07, agreed with Fig and Android; additive):
  `FB_DISPLAY_ASPECT_4_3`, input bits 12-16, `FbPadKind`, `set_pad`, `set_axes`, `pad_analog`,
  `rumble`, `FbFile`, `create_disc`, `set_disc`, `disc_id`, `card_size`/`read`/`write`/`dirty`/
  `insert`; `abi_minor()` returns 3; states without disc or cards. First core: fig-ffi v0.1.0
  (`8363b62`), landed with v0.1.1; `fbcore.h` has 138 functions.
- fig-ffi v0.1.1 (2026-10-08, `535fb12`): PAL games ran at half speed through fig-ffi (two
  `run_frame` calls per PAL VBlank, half the audio); fixed. No ABI change; `fbcore.h` and the
  goldens unchanged (hello.exe and the test disc are NTSC).
- Shipped v1.3 (2026-10-08, TestFlight 0.6.0 build 20261008.1414, from `1358635`): fig-ffi
  v0.1.1 and pear-ffi v0.2.0 alongside the four earlier cores.
- fig-ffi v0.2.0 (2026-10-08, `14f6a23`, branch `fig-020`): no ABI change; `fbcore.h` and the
  goldens unchanged. Its state format is version 2, so states saved by TestFlight 0.6.0 (version
  1) are `FB_ERR_STATE`: `auto.state` is discarded and the disc cold-boots with memory card 1, and
  old slots report "couldn't be loaded" (FigTests).
- pear-ffi v1.0.0 (`af9fb81`) and fig-ffi v1.0.0 (`2521759`), 2026-10-08:
  no ABI change; `fbcore.h` and every golden unchanged. Both keep state version 2, so Pear
  states from 0.6.0 carry over.
- Shipped (2026-10-08, TestFlight 0.7.0 build 20261008.1720, from `8be5b1d`): pear-ffi v1.0.0
  and fig-ffi v1.0.0.
- coconut-ffi v1.0.0 (`52e57fb`, 2026-10-13, branch `coconut`): a v1.3 core with no new ABI,
  using only the 4:3 flag and `set_axes` (coconut `docs/ffi-v1.3.md`). Golden
  `coconut-hello.a26` after 60 frames: FNV-1a 64 = `cabe7fa3072195f8` (160x206). 4096 zero
  bytes are `FB_ERR_ROM`. `fbcore.h` has 159 functions.
- kiwi-ffi v1.0.0 (`c5e4afd`, 2026-10-13, branch `kiwi`): `abi_minor` 3, using only v1.0 and
  v1.1 calls, plus the core-specific extras `fb_kiwi_set_region(core, bool us)` and
  `fb_kiwi_set_six_button(core, bool on)` (host inputs, kept across reset and state loads;
  kiwi `docs/ffi-v1.3.md`). Golden `kiwi-hello.pce` after 60 frames: FNV-1a 64 =
  `d43d374ff677d59d` (256x240). `fbcore.h` has 181 functions.
- cherry-ffi v1.0.0 (`1d5a162`, 2026-10-13, branch `cherry`): `abi_minor` 3, using only v1.0
  and v1.1 calls, plus the core-specific extra `fb_cherry_create_named(rom, len, file_name,
  out)`. Cart RAM is 32 KB for every cart, and states carry it (a load rolls the save back,
  as v1.2 rule (c) for Pear). Golden `cherry-hello.sms` after 60 frames: FNV-1a 64 =
  `8617a3520516c09d` (the 256x224 TV picture with border bands). `fbcore.h` has 202
  functions.
- **v1.4** (frozen 2026-10-12 at durian `05d9419`, agreed with Durian and Android;
  additive): `create_files` (files[0] the game, parent candidates found by CRC,
  stricter `FbFile` lifetimes, a 96 MB cart budget), the core-less `parent_set`, `title`,
  `game_id`, `set_machine`, `set_rtc`, `FbDurianCab` and `set_cab`; `abi_minor()` returns 4;
  rules a-d. First core: durian-ffi `3ac8632`. Durian's `fb_durian_set_name` is an extra outside
  the ABI.
- durian-ffi v1.0.0 (`aba5862`, 2026-10-13, branch `durian`): the first v1.4 core in the app.
  `fbcore.h` has 230 functions and declares `FbDurianCab`; fbcore checks Durian's `FbFile` with
  Fig's (`assert_fbfile!`, now its own macro, since Durian has no `FbPadKind`) and
  `FbDurianCab` at 24 bytes. The goldens (`durian-hello.neo` through `create`,
  `durian-hello.zip` through `create_files`: `fef1117855f638ce`; the clone `durian-helloc.zip`
  with its parent: `b2801006ca10cdde`) are in `golden.rs` and `CoreTests.swift`.
- plum-ffi v1.0.0 (`8731c2e`, 2026-10-13, branch `plum`): `abi_minor` 3, using only the v1.0
  and v1.1 calls and `FB_DISPLAY_ASPECT_4_3` (256 or 320 wide, every frame filling 4:3), no
  extras. Battery RAM or EEPROM is the save; states carry neither, so a load keeps the live
  save. Golden `plum-hello.md` after 60 frames: FNV-1a 64 = `01aa248b2266abdd` (320x224).
  `fbcore.h` has 250 functions.
- **v1.5** (frozen 2026-10-14 at starfruit `3736e11`, agreed with Starfruit and Android;
  additive): mask bits 17-20 = the C buttons (OR'd with RX/RY), `set_pak`,
  `set_expansion` (a power-on setting; a loaded state keeps its own RDRAM size until reset),
  `game_id` (`<game code>-<CRC1>` or `n64-<CRC1><CRC2>`, the desktop's save stem); `abi_minor()`
  returns 5. Named exception to Pear rule (a): an EEPROM may settle 512 → 2048 once, bytes
  kept. `card_*` slot = port on Starfruit (slot 0 is not `sram_*`, unlike Fig). No JIT on
  mobile. No core in the app links it yet; `fbcore.h` unchanged.
- v1.5 `game_id` clarified at implementation (2026-10-14, approved): with
  both CRC words zero (libdragon homebrew) the id is `n64-<FNV-1a 64 of the big-endian image,
  16 hex>`, e.g. `hello.z64` → "n64-2db94bd5470db650". Other carts unchanged.
- v1.5 Tests note (2026-10-14, no ABI change): Starfruit's `hello.z64` golden assumes the default
  8 MiB Expansion Pak.
- **v1.6** (frozen 2026-10-14 at kumquat `932c9b4`, agreed with Kumquat and Android;
  additive): `create_disc` for UMD images (ISO, CSO, CHD), `set_memstick` (a host
  folder that is `ms0:/`, a power-on setting) and `memstick_writes`, `game_id` (`DISC_ID` or
  `psp-<exe hash>`), `title`, the core-less `probe`; `abi_minor()` returns 6. Stick rules:
  case-insensitive paths, containment, quiet between calls, a live stick, fixed PSP error codes,
  a 1 GiB free-space cap. States carry an identity and no host paths. No JIT on mobile. No core
  in the app links it yet; `fbcore.h` unchanged.
- kumquat-ffi v1.0.0 (`b82dc14`, 2026-10-15, branch `kumquat`): the first v1.6 core in the app.
  `fbcore.h` has 278 functions; fbcore checks Kumquat's v1.0 and v1.1 types and its `FbFile`
  (`assert_fbfile!`). The workspace patches `rusty_h264-decoder` to kumquat's own copy at the
  same rev and holds `chd` at 0.3.4; no `-sys` crate or `cc` step joins `libfbcore.a`. The
  golden `kumquat-hello.pbp` (`4ffb41d17f9702b5`, `game_id` "psp-06494e2a2f2d5d8a") is in
  `golden.rs` and `CoreTests.swift`. On disk its states are zlib-compressed like every fruit's (StateStore).
- fig-ffi v1.0.1 (`9d0f877`, 2026-10-15): no ABI change; `fbcore.h` and the goldens unchanged.
  Its state format is version 3 (the MDEC timing), so earlier Fig states are `FB_ERR_STATE` and
  the boot falls back to the card, as FigTests checks.
