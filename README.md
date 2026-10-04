# Fruit Basket for iOS

One iOS app with the Fruit Basket emulators built in: Strawberry (Game Boy Advance) and Crabapple
(NES / Famicom). SwiftUI screens styled from the Fruit Basket mobile mockups, a Metal view for the
game picture, and the Rust cores linked in-process behind a C ABI. No PS2 for now.

Status: planning. See [docs/PLAN.md](docs/PLAN.md) for the architecture, work split and
milestones, and [docs/exploration/](docs/exploration/) for the read-only survey of the cores, the
shared crates, the launcher and the mockups it was based on.

Design input: [design/fruit-basket-mobile.zip](design/fruit-basket-mobile.zip) (26 phone mockups, 390×844 / 844×390).

Builds need macOS and Xcode; CI runs on the self-hosted Mac runner.

## Rust side

`rust/fbcore` is the app's one staticlib. It links `gba-ffi` and `nes-ffi` (CORE-ABI v1, pinned by
git rev in `rust/fbcore/Cargo.toml`) and re-exports their `fb_gba_*` / `fb_nes_*` symbols. A
dependency that hasn't landed yet is replaced by an in-repo stand-in under `rust/stubs/` (test
pattern, silence) and its `stub-*` feature is on.

- `scripts/gen-header.sh` regenerates `rust/fbcore/include/fbcore.h` with cbindgen (`--check` in CI).
- `scripts/build-xcframework.sh` (macOS) builds `build/FBCore.xcframework` for
  `aarch64-apple-ios` and `aarch64-apple-ios-sim`.
