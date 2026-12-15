# Contributing to Fruit Basket for iOS

Fruit Basket for iOS is one SwiftUI app with thirteen emulator cores built in (Strawberry GBA,
Fig PS1, Starfruit N64, Crabapple NES, Mulberry SNES, Olive GB/GBC, Pear DS, Plum Genesis,
Kumquat PSP, Cherry SMS/GG, Kiwi PC Engine, Durian Neo Geo, Coconut 2600), linked in-process
through one Rust staticlib (`rust/fbcore`) behind a C ABI. The game picture is a Metal view.

## Shared sources of truth

This repository defines three things the Android twin (fruit-basket-android) ports file for
file, so an edit here changes both apps:

- `docs/UI-SPEC.md`: the screens (§11 Olive, §12 Mulberry, §13 Pear, §14 Fig, §15 Coconut, §16
  Kiwi, §17 Cherry, §18 Durian, §19 Plum, §20 Kumquat, §21 Starfruit; §7 the frame queue).
- `docs/CORE-ABI.md`: the C ABI every core implements. Levels: Strawberry and Crabapple v1.0,
  Olive and Mulberry v1.1, Pear v1.2, Fig, Coconut, Kiwi, Cherry and Plum v1.3, Durian v1.4,
  Starfruit v1.5, Kumquat v1.6. Each core's own mapping is its repository's `docs/ffi-v1.x.md`.
- `App/Resources/tokens.json`: the theme, a byte-identical copy of `design/tokens.json`.

## Ground rules

- There are no commercial ROMs anywhere in this repository. `test-roms/` holds only free test
  programs, each with its licence and a row in `test-roms/README.md`.
- Rust and Swift goldens stay equal (`rust/fbcore/tests/golden.rs`,
  `Tests/FruitBasketTests/CoreTests.swift`). A golden moves only after its picture has been
  compared with the ROM's known-good image.
- `fbcore` keeps `lto = false`; `fbcore.h` is generated (`scripts/gen-header.sh --check`).
- Generated files are never edited by hand: `fbcore.h`, `Tokens.generated.swift`
  (`scripts/gen-theme.py`), `App/Resources/Licences/notices.json` (`scripts/gen-licences.py`,
  shared with Android) and the app icon (`scripts/gen-app-icon.py`).
- Never modify a keychain from CI or scripts.
- The Fruit Basket and fruit names, marks and icons are not MIT-licensed (see `NOTICE`); follow
  UI-SPEC and the design tokens.
- main moves only by fast-forward, one step at a time with CI green at each step. Work on a
  branch; delete merged branches afterwards. Several cores can land at once as stacked branches:
  run one tour at the stack head, then fast-forward main through each branch head in order.
- Commits are signed. A change that causes a regression doesn't go in.

## Layout

```
rust/fbcore/        the app's one Rust staticlib: links the thirteen *-ffi crates by git rev;
                    cbindgen/ configs and the generated include/fbcore.h; golden tests
App/Sources/        SwiftUI app: Core (FruitCore over fbcore.h), Emulation (loop, frame queue,
                    audio, saves), Render (Metal), Play, Launcher, Library, Theme, Components,
                    Storage
App/Resources/      fonts (OFL), asset catalog, tokens.json, notices.json, PrivacyInfo.xcprivacy
Tests/              unit tests (FruitBasket scheme)
UITests/            screenshot tour (FruitBasketScreenshots scheme)
test-roms/          free test ROMs the tests use, with their licences (README lists them)
design/             the design inputs the generators read: tokens.json and the lockup SVGs
licences/           what gen-licences.py cannot read from Cargo (notes.toml, extra/, fonts, std)
scripts/            header, xcframework, symbol guard, theme, icon and licence generators,
                    screenshot export, release.sh
docs/               CORE-ABI, UI-SPEC, RELEASING, APP-REVIEW, the Mulberry/Olive mock notes
```

## Build and test (macOS with Xcode)

You need Xcode with the **Metal Toolchain** component (`xcodebuild -downloadComponent
MetalToolchain`), Rust stable with `aarch64-apple-ios` and `aarch64-apple-ios-sim`, `cbindgen`
and `xcodegen`.

    scripts/build-xcframework.sh      # header check, both slices, symbol guard -> build/FBCore.xcframework
    xcodegen generate                 # FruitBasket.xcodeproj (generated, never committed)
    xcodebuild test -project FruitBasket.xcodeproj -scheme FruitBasket \
      -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO

- FruitBasket scheme: the unit tests, including golden framebuffer hashes for every core.
- FruitBasketScreenshots scheme: the UI tour. Then `scripts/export-screenshots.sh
  <xcresult> <outdir>` writes the named PNGs. Run it on a freshly erased simulator with nothing
  else building; the full tour can flake under load, so re-run a failing test alone before
  chasing a code bug.
- Rust only (works on any OS): `cd rust && cargo test -p fbcore`. The iOS cross-builds and
  `scripts/check-symbols.sh` also run without Xcode; Swift does not.
- Theme: `scripts/gen-theme.py` (CI runs `--check`). Licences: the `gen-licences.py` command in
  `.github/workflows/ci.yml`, after any dependency, core pin or `licences/` change.

## Shared docs

The fruit-basket repository's `docs/` (ECOSYSTEM, RELEASING, DEPS) cover re-pins and releases
across the fruits. Re-pinning and adding a core in this app: `docs/RELEASING.md`.

## CI

`.github/workflows/ci.yml` runs on a GitHub-hosted macOS runner, started by hand
(workflow_dispatch): the Rust tests, the xcframework with its symbol guard, the theme and
licence checks, XcodeGen and the FruitBasket scheme on an iPhone simulator. The screenshot tour
and releases are not part of CI.

## Releasing (by hand)

TestFlight builds are cut by hand on a Mac; no workflow signs or uploads. In short (details,
one-time setup and troubleshooting in `docs/RELEASING.md`):

1. Bump `MARKETING_VERSION` in `project.yml` on main, in its own commit. A manual CI run is
   green on that commit and the full screenshot tour passes on it.
2. On the Mac, with an **Admin** App Store Connect API key in `~/.appstoreconnect/private_keys/`
   and `ASC_KEY_ID` / `ASC_ISSUER_ID` set: `scripts/release.sh --check-only`, then
   `scripts/release.sh` (archive, check, upload).
3. When the build shows as VALID, enter "What to Test" in App Store Connect › TestFlight.
4. Record the build in `docs/RELEASING.md` (version, build number, commit).
