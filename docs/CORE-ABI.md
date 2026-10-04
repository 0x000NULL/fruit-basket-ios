# Core ABI (v1)

This is the C ABI that every emulator core exposes to the iOS app. Strawberry implements it in
`GBA_Emulator/gba-ffi` with the prefix `fb_gba_`. Crabapple implements it in `crabapple/nes-ffi`
with the prefix `fb_nes_`. Both function sets have the same shape, so Swift can wrap them in one
`FruitCore` protocol.

## Crate layout

- **`gba-ffi` and `nes-ffi`** are `crate-type = ["rlib"]` and must not be `staticlib`. They live
  in the emulator repos, next to the core whose API they wrap. Each exports `#[unsafe(no_mangle)]
  pub extern "C"` functions and depends only on its core (with `savestate` enabled), plus anything
  pure-Rust it needs. They must not depend on minifb, cpal, gilrs, `dirs`, zip or clap.
- **`fruit-basket-ios/rust/fbcore`** is the only `staticlib`. It depends on both FFI crates, pinned
  by git rev, and re-exports their symbols. Two Rust staticlibs in one app would duplicate std's
  symbols, which is why there is only one.
- **The header.** cbindgen does not emit functions from dependency crates, so `scripts/gen-header.sh`
  runs it once per crate (gba-ffi: shared types plus `fb_gba_*`; nes-ffi: `fb_nes_*` with the
  shared types excluded; fbcore: `fbcore_*`) and stitches `fbcore.h` together. `--check` fails if
  the committed header is stale.
- **Shared types are duplicated in Rust and must stay identical.** Both FFI crates define
  `#[repr(C)] enum FbStatus { Ok = 0, ErrArg, ErrRom, ErrBios, ErrState, ErrSave, ErrPanic }` and
  `#[repr(C)] struct FbInfo` with the six `u32` fields below, under exactly those Rust names.
  cbindgen renames the variants to `FB_OK`, `FB_ERR_*`. fbcore const-asserts that the two crates
  agree, so drift fails to compile.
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
- **Version.** `fb_<x>_abi_version()` returns `1`. Bump it on any signature or semantic change and
  record the change below.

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

### Input mask (one layout for both cores, per port)

| bit | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|---|
| button | A | B | Select | Start | Right | Left | Up | Down | R | L |

This is the GBA hardware bit order. The NES FFI remaps it to `nes_core::Buttons`, and NES ignores
bits 8 and 9. A bit set to 1 means pressed. Turbo, fast-forward and rewind are app-side behaviour,
not input bits.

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

## Changes

- v1 (2026-10-04): first version.
- v1 clarifications (2026-10-04, no ABI change): the header is stitched from per-crate cbindgen
  runs; the Rust spellings of `FbStatus` and `FbInfo` are fixed; the app calls `audio_read` from
  the emulation thread after each frame and feeds an SPSC ring that the audio render callback
  drains (never from the audio thread, since a core is single-threaded).
- Shipped (2026-10-04, TestFlight build 20261004.2122): gba-ffi at GBA_Emulator `10de245`,
  nes-ffi at crabapple `6f71cbb`, both ABI version 1. fbcore builds with `lto = false`.
