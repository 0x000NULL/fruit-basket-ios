# Fruit Basket for iOS

One iOS app with two Fruit Basket emulators built in: **Strawberry** (Game Boy Advance) and
**Crabapple** (NES / Famicom). The Rust cores are linked in-process behind a C ABI; the app is
SwiftUI with a Metal view for the game picture. It ships no games: you add your own.

**Status:** on TestFlight as **build 20261004.2122** (App Store name "Fruit Basket Emu"),
installed and play-tested on a real device, one GBA and one NES game, with picture and
sound as expected. Milestones M0–M5 are done; see [docs/PLAN.md](docs/PLAN.md) for the history,
the deviations from the plan, and open items.

## What it does

- **Library:** your games as covers or a list. Filter chips (All / Strawberry / Crabapple), Find,
  sort by Recent, A–Z or Most played, and a Continue card. Covers are captured title frames,
  or a hatched placeholder. Play time and last played are kept per game.
- **Add your games:** the Files importer takes `.gba`, `.nes` or a `.zip` holding one, and sorts
  each into the right fruit. Files dropped into the app's folder in Files appear too.
- **Play:**
  - Integer scale in device pixels. The landscape picture never sits under the controls (UI-SPEC
    §1.4/§4.2). Fill is optional.
  - Multi-touch overlay with d-pad diagonals, NES Turbo and GBA fast-forward.
  - NES rewind: hold to step back.
  - Game controllers: Menu pauses, and the overlay hides. Keyboards don't count as controllers.
- **Pause:**
  - Four save-state slots with thumbnails, and a Saved toast with Undo.
  - Integer/Fill, controls, Quit.
  - The `.sav` and an auto-save state are written on quit and backgrounding. Continue resumes,
    and falls back to the `.sav` if the state no longer loads.
- **Basket and Settings:**
  - Basket is a catalogue of the built-in fruits, plus "still growing" ones.
  - Settings covers appearance (Paper / Night / System), play defaults, controllers, storage and
    licences.

## Layout

```
rust/fbcore/        the app's one Rust staticlib: links gba-ffi + nes-ffi (CORE-ABI v1), fbcore.h
App/Sources/        SwiftUI app: Core (FruitCore over fbcore.h), Emulation (loop, audio, saves),
                    Render (Metal), Play, Launcher, Library, Theme, Components, Storage
App/Resources/      fonts (OFL), asset catalog, tokens.json, PrivacyInfo.xcprivacy
Tests/              unit tests (FruitBasket scheme)
UITests/            screenshot tour (FruitBasketScreenshots scheme)
test-roms/          the two free (MIT) test ROMs the tests use
scripts/            header, xcframework, symbol guard, theme and icon generators, release
docs/               plan, ABI, UI spec, releasing, review notes, working notes
```

The emulator cores live in their own (private) repos, `GBA_Emulator` (gba-ffi) and `crabapple`
(nes-ffi), and are pinned by git rev in `rust/fbcore/Cargo.toml`.

## Build and test (macOS with Xcode only)

You need Xcode with the **Metal Toolchain** component (`xcodebuild -downloadComponent
MetalToolchain`), Rust stable with `aarch64-apple-ios` and `aarch64-apple-ios-sim`, `cbindgen` and
`xcodegen`.

    scripts/build-xcframework.sh      # header check, both slices, symbol guard → build/FBCore.xcframework
    xcodegen generate                 # FruitBasket.xcodeproj (generated, never committed)
    xcodebuild test -project FruitBasket.xcodeproj -scheme FruitBasket \
      -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO

- **FruitBasket** scheme: 71 unit tests, including golden framebuffer hashes for both cores
  (they match the Rust goldens in `rust/fbcore/tests/golden.rs`).
- **FruitBasketScreenshots** scheme: the UI tour (first run, the full flow, largest text). Then
  `scripts/export-screenshots.sh <xcresult> <outdir>` writes the named PNGs.
- Rust only (works on Windows too): `cd rust && cargo test -p fbcore`.

CI (`.github/workflows/ci.yml`) runs all of this on the self-hosted Mac runner. It stays red until
the `FB_DEPS_TOKEN` secret exists.

## Release

From a logged-in Terminal on the Mac, with an **Admin** App Store Connect API key in
`~/.appstoreconnect/private_keys/`:

    scripts/release.sh --check-only   # verify the key and the app record
    scripts/release.sh                # archive, check, upload to TestFlight

See [docs/RELEASING.md](docs/RELEASING.md).

## Docs

- [docs/CORE-ABI.md](docs/CORE-ABI.md): the C ABI both cores implement
- [docs/UI-SPEC.md](docs/UI-SPEC.md): the screens, with §10 listing what differs in the shipped build
- [docs/RELEASING.md](docs/RELEASING.md): TestFlight setup and how to cut a build
- [docs/APP-REVIEW.md](docs/APP-REVIEW.md): App Review notes and privacy answers (draft)
- [test-roms/README.md](test-roms/README.md): test ROM sources and licences
- Design input: [design/fruit-basket-mobile.zip](design/fruit-basket-mobile.zip) (unzip into
  the gitignored `design/mockups/`)
