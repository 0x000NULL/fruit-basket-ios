# Fruit Basket for iOS

One iOS app with thirteen Fruit Basket emulators built in: **Strawberry** (Game Boy Advance, No. 2),
**Fig** (PlayStation, No. 4), **Starfruit** (Nintendo 64, No. 5), **Crabapple** (NES / Famicom,
No. 7), **Mulberry** (Super Nintendo, No. 8), **Olive** (Game Boy / Game Boy Color, No. 9),
**Pear** (Nintendo DS, No. 10), **Plum** (Genesis / Mega Drive, No. 11), **Kumquat**
(PlayStation Portable, No. 14), **Cherry** (Master System / Game Gear, No. 17), **Kiwi** (PC
Engine, No. 18), **Durian** (Neo Geo, No. 21) and **Coconut** (Atari 2600, No. 22). The Rust cores are linked in-process behind a C ABI; the app is
SwiftUI with a Metal view for the game picture. It ships no games: you add your own.

**Status (2026-10-15):** on TestFlight as **0.9.0, build 20261015.2158** (App Store name "Fruit
Basket Emu"), from main `c63d1a0`, with twelve fruits: Strawberry v1.7.1, Fig v1.0.1,
Crabapple v1.0.0, Olive v0.3.0, Mulberry v0.3.1, Pear v1.0.0, Kumquat v1.0.0 (new in 0.9.0, the
first on the frame queue), and v1.0.0 of Plum, Cherry, Kiwi, Durian and Coconut. 0.8.0
(`20261013.0351`) added those five.
Earlier builds were 0.1.0 (`20261004.2122`, GBA + NES, play-tested on a device), 0.2.0
(`20261005.2308`, Olive and Mulberry added), 0.3.0 (`20261006.0219`, Mulberry v0.3.0), 0.4.0
(`20261007.0414`, all four re-pinned), 0.5.0 (`20261007.2302`, Pear added), 0.6.0
(`20261008.1414`, Fig added) and 0.7.0 (`20261008.1720`, Pear and Fig v1.0.0). Starfruit
(v1.0.0, on the frame queue) is on branch `starfruit`, for the next build. See
the git history for the earlier milestones.

## What it does

- **Library:** your games as covers or a list. Filter chips (All and one per fruit), Find,
  sort by Recent, A–Z or Most played, and a Continue card. Covers are captured title frames,
  or a hatched placeholder. Play time and last played are kept per game.
- **Add your games:** the Files importer takes `.gba`, `.nes`, `.gb`, `.gbc`, `.sfc`, `.smc`,
  `.nds` or a `.zip` holding one, and sorts each into the right fruit. Files dropped into the app's
  folder in Files appear too.
- **Play:**
  - Integer scale in device pixels. The landscape picture never sits under the controls (UI-SPEC
    §1.4/§4.2). Fill is optional.
  - A multi-touch overlay with d-pad diagonals, laid out per fruit: NES Turbo, GBA/GB/SNES
    fast-forward, SNES L/R and the X/Y/A/B diamond.
  - NES rewind: hold to step back.
  - Game controllers, mapped by button position (north → X, west → Y on SNES): Menu pauses, and
    the overlay hides. Keyboards don't count as controllers.
- **Per fruit:**
  - **Olive:** four shades for Game Boy games (Pea soup, Pocket, Backlight, Paper), per game or
    for every game. Color games keep their own colours. The cartridge clock follows the device.
  - **Mulberry:** the picture is laid out from the 256×224 base, so hi-res and interlaced
    frames fill the same rectangle. 8:7 square pixels or 4:3 TV. Pause shows the cartridge's
    enhancement chip. Battery saves are `.srm`.
  - **Pear:** both DS screens, stacked in portrait and Top large or Side by side in landscape.
    The bottom screen takes the stylus (a touch no control claims). Pause can close the lid.
  - **Fig:** a PS1 game is a folder (a cue and its bins, or "Disc N" subfolders, or an `.m3u`),
    read from its files, never loaded into memory. Every picture fills 4:3. The overlay has
    L2/R2 and an Analog key; controller sticks are sticks. Multi-disc games swap discs from
    Pause. Memory card 1 is `<Title>.mcd` beside the folder.
  - **Coconut:** `.a26` cartridges in the 2600's fixed 4:3 television window. One Fire button,
    Select and Reset; the difficulty and TV TYPE switches are in Pause. Paddle games turn the
    knob with the d-pad or a stick. No saves.
  - **Kiwi:** `.pce` HuCards; the region comes from the file name ("(Japan)" is a PC Engine).
    II and I, or the Avenue Pad 6's six buttons as a per-game choice. Square or TV pixels.
    The 2 KB backup RAM is the `.sav`.
  - **Cherry:** `.sms` and `.gg`, created with the file name (system and region). 1, 2 and the
    console's Pause (or the Game Gear's Start). The `.sav` appears once the game writes cart
    RAM; a state load rolls it back, so the app keeps a `.sav.bak`.
  - **Durian:** Neo Geo zip sets kept whole (and `.neo` files), read through callbacks; a clone
    finds its parent by set name and says which zip it needs. Saves are `<set>.sav`, as on the
    desktop. MVS or AES, region and free play per game.
  - **Plum:** `.md`, `.gen` and `.smd` (never `.bin`). A B C and Start, plus X Y Z and Mode when
    the cart's header lists a 6-button pad. Every frame fills 4:3. Battery RAM or EEPROM is the
    `.sav`; a state load keeps it.
- **Pause:**
  - Four save-state slots with thumbnails, and a Saved toast with Undo.
  - Integer/Fill, controls, Quit.
  - The battery save (`.sav`, or `.srm` for SNES) and an auto-save state are written on quit
    and backgrounding. Continue resumes, and falls back to the battery save if the state no
    longer loads.
- **Basket and Settings:**
  - Basket is a catalogue of the five built-in fruits, plus "still growing" ones.
  - Settings covers appearance (Paper / Night / System), play defaults, the Game Boy palette,
    the SNES aspect, controllers, storage, core versions and licences.

## Layout

```
rust/fbcore/        the app's one Rust staticlib: links gba-ffi, nes-ffi (CORE-ABI v1.0) and
                    olive-ffi, snes-ffi (v1.1); generated fbcore.h
App/Sources/        SwiftUI app: Core (FruitCore over fbcore.h), Emulation (loop, audio, saves),
                    Render (Metal), Play, Launcher, Library, Theme, Components, Storage
App/Resources/      fonts (OFL), asset catalog, tokens.json, PrivacyInfo.xcprivacy
Tests/              unit tests (FruitBasket scheme)
UITests/            screenshot tour (FruitBasketScreenshots scheme)
test-roms/          the six free (MIT) test ROMs the tests use, one or two per system
scripts/            header, xcframework, symbol guard, theme and icon generators, CI git auth, release
docs/               plan, ABI, UI spec, releasing, Mac setup, review notes, working notes
```

The emulator cores live in their own private repos, `GBA_Emulator` (gba-ffi), `crabapple`
(nes-ffi), `olive` (olive-ffi), `mulberry` (snes-ffi), `pear` (pear-ffi), `fig` (fig-ffi), `coconut` (coconut-ffi), `kiwi` (kiwi-ffi), `cherry` (cherry-ffi) and `durian` (durian-ffi). They're pinned by git rev, each at a release
tag's commit, in `rust/fbcore/Cargo.toml`.

## Build and test (macOS with Xcode only)

You need Xcode with the **Metal Toolchain** component (`xcodebuild -downloadComponent
MetalToolchain`), Rust stable with `aarch64-apple-ios` and `aarch64-apple-ios-sim`, `cbindgen` and
`xcodegen`.

    scripts/build-xcframework.sh      # header check, both slices, symbol guard → build/FBCore.xcframework
    xcodegen generate                 # FruitBasket.xcodeproj (generated, never committed)
    xcodebuild test -project FruitBasket.xcodeproj -scheme FruitBasket \
      -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO

- **FruitBasket** scheme: 160 unit tests, including golden framebuffer hashes for every core
  (they match the Rust goldens in `rust/fbcore/tests/golden.rs`).
- **FruitBasketScreenshots** scheme: the 12-test UI tour (first run, largest text, the full
  flow, and the Olive, Mulberry, Pear, Fig, Coconut, Kiwi, Cherry, Durian and Plum tours). Then `scripts/export-screenshots.sh <xcresult> <outdir>`
  writes the named PNGs. Run it on a freshly erased simulator with nothing else building; see
  the flake history in [docs/WORKING-NOTES.md](docs/WORKING-NOTES.md).
- Rust only (works on Windows too): `cd rust && cargo test -p fbcore` (37 tests, sixteen goldens).

CI (`.github/workflows/ci.yml`) runs all of it except the tour on the self-hosted Mac runner,
and is green on main. The `FB_DEPS_TOKEN` secret is set; it is a classic PAT for now, and a
fine-grained one is still owed (RELEASING.md, step 8).

## Release

From a logged-in Terminal on the Mac, with an **Admin** App Store Connect API key in
`~/.appstoreconnect/private_keys/`:

    scripts/release.sh --check-only            # verify the key and the app record
    scripts/release.sh                         # archive, check, upload to TestFlight

The version comes from `MARKETING_VERSION` in `project.yml`: bump it there before each release.
`--marketing X.Y.Z` overrides it for one build.

Releases are cut and approved on the Mac. See
[docs/RELEASING.md](docs/RELEASING.md), which also covers re-pinning a core.

## Docs

- [docs/CORE-ABI.md](docs/CORE-ABI.md): the C ABI every core implements (v1.0, plus v1.1 for Olive
  and Mulberry, v1.2 for Pear, v1.3 for Fig, Coconut and Plum, and v1.4 for Durian)
- [docs/UI-SPEC.md](docs/UI-SPEC.md): the screens; §10 lists what differs in the shipped build,
  §11 is Olive, §12 is Mulberry, §13 is Pear, §14 is Fig, §15 is Coconut, §16 is Kiwi, §17 is Cherry, §18 is Durian and §19 is Plum
- [docs/RELEASING.md](docs/RELEASING.md): TestFlight setup, cutting a build, re-pinning or adding a core
- [docs/APP-REVIEW.md](docs/APP-REVIEW.md): App Review notes and privacy answers (draft)
- [test-roms/README.md](test-roms/README.md): test ROM sources and licences
- Design input: [design/fruit-basket-mobile.zip](design/fruit-basket-mobile.zip) (unzip into
  the gitignored `design/mockups/`) and the Olive/Mulberry mocks in `docs/mocks/mulberry-olive/`
