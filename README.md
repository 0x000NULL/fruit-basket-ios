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
git rev in `rust/fbcore/Cargo.toml`) and re-exports their `fb_gba_*` / `fb_nes_*` symbols. Both
repos are private: locally git's own credentials fetch them; CI uses the `FB_DEPS_TOKEN` secret.
Free test ROMs live in `test-roms/`.

- `scripts/gen-header.sh` regenerates `rust/fbcore/include/fbcore.h` with cbindgen (`--check` in CI).
- `scripts/build-xcframework.sh` (macOS) builds `build/FBCore.xcframework` for
  `aarch64-apple-ios` and `aarch64-apple-ios-sim`.

## CI

`.github/workflows/ci.yml` runs on every push on the self-hosted Mac (`[self-hosted, macOS,
ARM64, ios]`):
- the Rust goldens
- `scripts/build-xcframework.sh` (header check plus symbol guard)
- `xcodegen generate`
- `xcodebuild test` on the newest iPhone 17 simulator

`m0-probe.yml` is a manual runner check.

Repository secret: **`FB_DEPS_TOKEN`**. This is a fine-grained PAT limited to
`0x000NULL/GBA_Emulator` and `0x000NULL/crabapple`, with *Contents: Read-only*. The runner's
launchd context can't read the login keychain, so `scripts/ci-git-auth.sh` hands this token to
git through environment-only config, scoped to those two repos. It is never written to the
runner's `~/.gitconfig`.
