# Releasing Fruit Basket to TestFlight

**Supported path:** `scripts/release.sh`, run on the Mac from a normal logged-in Terminal. It
builds the core, archives Release, checks the archive, then signs and uploads. Signing is
automatic: Xcode uses an App Store Connect API key to create or reuse the distribution
certificate and profiles, and the login keychain (available in a GUI session) holds them. The
script never touches the keychain. **The key must have the Admin role** (see setup step 3).


**CI** (`.github/workflows/testflight.yml`) runs the same script. It counts as supported only
once cloud signing is proven on the runner (see the end of this file). Until then, use the
script.

## The app (as set up for the first TestFlight build, 2026-10-04)

| | |
|---|---|
| App Store name | **Fruit Basket Emu** ("Fruit Basket" was taken) |
| On-device name | **Fruit Basket**: `CFBundleDisplayName` in `project.yml` sets it explicitly |
| Bundle ID | `net.ethanaldrich.fruitbasket`, an explicit App ID |
| App Store Connect app ID | `6819084029` |
| SKU | `fruit-basket` |
| Team | `BA256NPZGA` |

Builds so far, all uploaded by `scripts/release.sh` from a logged-in Terminal on the Mac:

| Version | Build | From main | Fruits |
|---|---|---|---|
| 0.1.0 | `20261004.2122` | not recorded | Strawberry (GBA), Crabapple (NES) |
| 0.2.0 | `20261005.2308` | `78811a5` | + Olive v0.2.0 (GB/GBC), Mulberry v0.2.0 (SNES) |
| 0.3.0 | `20261006.0219` | `60a8783` | Mulberry re-pinned to v0.3.0 |
| 0.4.0 | `20261007.0414` | `f5fed97` | All four re-pinned: Strawberry v1.7.1, Crabapple v0.12.1, Olive v0.3.0, Mulberry v0.3.1 |
| 0.5.0 | `20261007.2302` | `78f16f3` | + Pear v0.1.1 (DS), Crabapple v1.0.0; tour 6/6 on `78f16f3`; VALID |
| 0.6.0 | `20261008.1414` | `1358635` | + Fig v0.1.1 (PS1), Pear v0.2.0; tour 7/7 on `1358635`; VALID |
| 0.7.0 | `20261008.1720` | `8be5b1d` | Pear v1.0.0, Fig v1.0.0 (Fig states from 0.6.0 reset, cards kept); tour 7/7 on `8be5b1d`; VALID |
| 0.8.0 | `20261013.0351` | `6ce1859` | + Plum (Genesis), Cherry (SMS / GG), Kiwi (PCE), Durian (Neo Geo), Coconut (2600), all v1.0.0; tour 12/12 on `a2081f9` (same code); VALID |
| 0.9.0 | `20261015.2158` | `c63d1a0` | + Kumquat v1.0.0 (PSP, the frame queue), Fig v1.0.1 (Fig states from 0.8.0 reset, cards kept), status-bar backing, full-size Pause slots; tour 14/14 on `c63d1a0` (Cherry and Kiwi on a re-run alone); VALID |
| 0.10.0 | `20261016.1508` | `e3ad3d7` | + Starfruit v1.0.0 (N64, the frame queue, the Controller Pak and Rumble Pak); tour 15/15 on `acfc0da`, testTour + testStarfruitTour on `e3ad3d7`; VALID |

- **Version:** `MARKETING_VERSION` in `project.yml` (target `FruitBasket`, `settings.base`) is
  the version TestFlight shows. It is `0.8.0` today, which is already on TestFlight. **Bump it on
  main, in its own commit, before cutting the next release**; the version number is chosen then. `release.sh` uses it by default,
  prints it in the preflight, and fails if the archived app's `CFBundleShortVersionString`
  doesn't match. `--marketing X.Y.Z` overrides it for one build without editing the file (0.2.0,
  0.3.0 and 0.4.0 were cut that way, while the file still said 0.1.0; 0.5.0 came from the
  file). The `testflight.yml` input of
  the same name does the same.
- **Build number:** the UTC timestamp `YYYYMMDD.HHMM`, so local and CI builds always increase.
  Override it with `BUILD_NUMBER`.
- **"What to Test"** isn't set by the script. Enter it in App Store Connect › TestFlight once the
  build shows as VALID (it was entered by hand for 0.2.0).
  From 0.7.0 it can be set through the App Store Connect API.
  When a core's state version changes, the text says which states reset and that
  battery saves and memory cards are kept (0.7.0 did this for Fig).

## One-time setup (done; kept for a new machine or a new key)

1. **App ID.** `net.ethanaldrich.fruitbasket` is registered as an explicit App ID; it was only
   registered on release day. Development archives didn't need it, because they signed with
   the team's wildcard development profile. App Store distribution requires the explicit App ID.
   No capabilities are needed.
2. **App record.** App Store Connect › Apps › **+** › New App: platform iOS, primary language
   English (U.S.), bundle ID `net.ethanaldrich.fruitbasket`, user access Full. It now exists as
   above.
3. **API key, which must have the Admin role.**
   - App Store Connect › Users and Access › Integrations › App Store Connect API › Team Keys
     › **+**.
   - Access: **Admin**. Cloud signing needs it: with `-allowProvisioningUpdates`, an Admin key
     lets Xcode create the Distribution certificate and the App Store profile automatically.
   - An **App Manager** key gets through the archive but fails at export with *"You haven't
     been given access to cloud-managed distribution certificates"*.
   - Download the `.p8`; it can only be downloaded once. Note the **Key ID** and the
     **Issuer ID** shown above the key list.
4. **Put the key where Xcode and the script look for it** (on the Mac):

       mkdir -p ~/.appstoreconnect/private_keys
       mv ~/Downloads/AuthKey_<KEYID>.p8 ~/.appstoreconnect/private_keys/
       chmod 600 ~/.appstoreconnect/private_keys/AuthKey_<KEYID>.p8

   Add to `~/.zshrc` (these are IDs, not secrets):

       export ASC_KEY_ID=<KEYID>
       export ASC_ISSUER_ID=<ISSUER-UUID>

   Then verify the setup without building anything:

       scripts/release.sh --check-only

   It checks four things, with read-only API calls:
   - the key file signs
   - App Store Connect accepts the key (the IDs match and the key isn't revoked)
   - the key looks like an Admin key: it can read Users and Access, which App Manager keys
     can't; this is a warning, not a failure
   - the app record for `net.ethanaldrich.fruitbasket` exists

5. **Internal testers.** In App Store Connect › the app › TestFlight › Internal Testing, create
   a group (e.g. "Internal") and add yourself. Internal builds need no Beta App Review.
6. **App Privacy** (App Store Connect › the app › App Privacy): answer per
   [APP-REVIEW.md](APP-REVIEW.md#privacy-label): *Data Not Collected*.
7. **Export compliance.** `ITSAppUsesNonExemptEncryption` is `NO` in Info.plist, so builds
   skip the encryption question.
8. **Repository secrets** (`0x000NULL/fruit-basket-ios` › Settings › Secrets and variables ›
   Actions):
   - `FB_DEPS_TOKEN` **is set** and CI is green. It needs read access to `GBA_Emulator`,
     `crabapple`, `olive`, `mulberry`, `pear`, `fig`, `coconut`, `kiwi`, `cherry`, `durian` and `plum`. It was first set on
     2026-10-05, and on 2026-10-06 it was replaced with a new **classic** PAT, which reaches
     every repo of the account, `pear`, `fig`, `coconut`, `kiwi`, `cherry`, `durian` and `plum` included
     (CI fetched each on 2026-10-13). Still owed: swap it for a fine-grained PAT with only
     Contents: read on those eleven repos.
     `scripts/ci-git-auth.sh` scopes the git rewrite to exactly those ten repos, so a new
     core repo needs adding there and to the token's scope.
   - `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` are needed only for `testflight.yml`, and
     must hold the **Admin** key. For the last one:
     `base64 -i AuthKey_<KEYID>.p8 | gh secret set ASC_KEY_P8 -R 0x000NULL/fruit-basket-ios`.
     They weren't set as of 2026-10-06; releases don't need them.

## Who approves a release

A release is approved on the Mac, where `release.sh` runs.

## Cutting a build (supported: local)

On the Mac, in Terminal:

    cd ~/src/fruit-basket-ios
    git pull --ff-only
    scripts/release.sh                     # version from project.yml; --marketing X.Y.Z overrides

The script:
1. Preflight: the tools are installed, the Metal Toolchain is installed, and the API key is
   found.
2. `scripts/build-xcframework.sh`: header check, both slices, and the symbol guard. The private
   core repos come through your own git credentials.
3. `xcodegen generate`.
4. `xcodebuild archive`: Release, generic iOS, `-allowProvisioningUpdates` with the API key,
   and `CURRENT_PROJECT_VERSION` set to the timestamp build number.
5. Checks: no `TestROMs/` in the app, `PrivacyInfo.xcprivacy` present, the FFI symbols
   exported, and the printed `CFBundleVersion`.
6. `xcodebuild -exportArchive` with `scripts/ExportOptions.plist`, which uploads.

App Store Connect takes 5–30 minutes to process the build. Then it shows in TestFlight for the
internal group. The logs are `build/archive.log` and `build/export.log`.

Dry run without uploading (it works before the API key exists, but signing may fail):

    scripts/release.sh --no-upload

## Re-pinning a core

The cores tag their releases. On Windows:

1. Check the tag really is the stated commit:
   `git ls-remote --tags https://github.com/0x000NULL/<repo> | grep vX.Y.Z`. The `^{}`
   (peeled) line is the commit to pin; the other line is the tag object.
2. On a branch, change the `rev` in `rust/fbcore/Cargo.toml` (keep the comment's version in
   step), then run `cd rust && cargo update -p <crate>`. Check the `Cargo.lock` diff touches
   only that core's packages.
3. Run `cargo test -p fbcore --locked` and `cargo clippy -p fbcore --all-targets --locked --
   -D warnings`. The goldens are part of the tests. If a golden moves, compare the new picture
   with the ROM's known-good image, then update `golden.rs` and `CoreTests.swift` together.
4. Run `scripts/gen-header.sh --check`. If the ABI changed, regenerate and commit `fbcore.h`.
5. Run `cargo build -p fbcore --release --locked --target aarch64-apple-ios` (and `-ios-sim`),
   then `scripts/check-symbols.sh rust/target/<target>/release/libfbcore.a`. Expect every
   header function (311 with Starfruit, 278 with Kumquat, 250 with Plum, 230 with Durian, 202 with Cherry, 181 with Kiwi, 159 with Coconut, 138 before it, 106 before Fig, 83 before Pear) to be exported.
6. Commit, push the branch, and wait for green CI.
7. Have the Mac run the full 5-test FruitBasketScreenshots scheme on the branch head. It's
   required before a TestFlight build, and its Basket shot (10a) shows the pinned core versions.
8. Fast-forward main to the branch (one step per commit if several, with CI green each time),
   then delete the branch. Exception (2026-10-06): the four-core
   re-pin went to main in one step, to `c68fe6b`. Each core commit had passed steps 3–5
   locally, and CI was green on the head only (run 37568191337).

Every re-pin so far (olive 0.1.0 → 0.2.0, mulberry 0.1.0 → 0.2.0 → 0.3.0, and all four cores
on 2026-10-06) left `fbcore.h` and all six goldens unchanged.

**Current pins (main, shipped in TestFlight 0.10.0).** Every core is at its latest tag.
The v1.0.0 re-pins moved only pear's three packages and fig's two, and left `fbcore.h` and every
golden unchanged. Pear states carry over (STATE_VERSION 2 in both; a v0.2.0 state loads in v1.0.0
and replays the same frames). Fig states from 0.6.0 (version 1) don't load in v0.2.0 or later
(version 2): the app cold-boots and keeps the card (FigTests), and 0.7.0's What to Test said so.
Fig v1.0.1 moves to state version 3 (the MDEC timing), so 0.7.0's and 0.8.0's Fig states are
refused the same way; the movie fix and that go in the next What to Test. Kumquat's pin also
patches `rusty_h264-decoder` to kumquat's own copy at the same rev (`rust/Cargo.toml`: a
`[patch]` doesn't carry over to a git dependency) and holds `chd` at 0.3.4, as frozen in
CORE-ABI v1.6.

| Crate (repo) | Pinned | Commit (peeled) | Was |
|---|---|---|---|
| `gba-ffi` (GBA_Emulator) | v1.7.1 | `064d643` | 1.7.0 `10de245` |
| `nes-ffi` (crabapple) | v1.0.0 | `a1e3fab` | v0.12.1 `489e702` (0.12.0 `6f71cbb` before) |
| `olive-ffi` (olive) | v0.3.0 | `ac01397` | v0.2.0 `3ef3b93` |
| `snes-ffi` (mulberry) | v0.3.1 | `fbb2790` | v0.3.0 `4a15cee` |
| `pear-ffi` (pear) | v1.0.0 | `af9fb81` | v0.2.0 `0610ea7` (0.6.0); v0.1.1 `bdeb233` (0.5.0) |
| `fig-ffi` (fig) | v1.0.1 | `9d0f877` | v1.0.0 `2521759` (0.7.0, 0.8.0); v0.2.0 `14f6a23` (never shipped); v0.1.1 `535fb12` (0.6.0) |
| `coconut-ffi` (coconut) | v1.0.0 | `52e57fb` | new in 0.8.0 |
| `kiwi-ffi` (kiwi) | v1.0.0 | `c5e4afd` | new in 0.8.0 |
| `cherry-ffi` (cherry) | v1.0.0 | `1d5a162` | new in 0.8.0 |
| `durian-ffi` (durian) | v1.0.0 | `aba5862` | new in 0.8.0 |
| `plum-ffi` (plum) | v1.0.0 | `8731c2e` | new in 0.8.0 |
| `kumquat-ffi` (kumquat) | v1.0.0 | `b82dc14` | new in 0.9.0 |
| `starfruit-ffi` (starfruit) | v1.0.0 | `d31cb51` | new in 0.10.0 |


## Adding a core

A new fruit, as done for Olive and Mulberry (2026-10-05), Pear (2026-10-07), Fig (2026-10-08)
Coconut, Kiwi, Cherry, Durian and Plum (2026-10-13), Kumquat (2026-10-15, the first fruit
on the frame queue: `Fruit.usesFrameQueue`), and Starfruit (2026-10-15, the second, and the
first with two saves and rumble). Start only on
an agreed ABI: a core that needs calls CORE-ABI lacks
gets a new additive revision first (Pear: v1.2), written into [CORE-ABI.md](CORE-ABI.md).
Work on a branch named after the fruit.

1. **Pin.** Peel the release tag (`git ls-remote --tags ... | grep vX.Y.Z`; the `^{}` line),
   add the crate to `rust/fbcore/Cargo.toml` by `rev`, with a comment naming the fruit, the ABI
   level and the version. `cargo update -p <crate>` refuses a crate that isn't in the lock yet;
   run `cargo metadata --format-version 1 > /dev/null` instead, and check the `Cargo.lock` diff
   only adds that core's packages.
2. **Access.** If the repo is private, add it to `scripts/ci-git-auth.sh`, to the token comment
   in `.github/workflows/ci.yml`, and to `FB_DEPS_TOKEN`'s scope (step 8 above).
3. **fbcore.** `pub use` the crate; add it to `build.rs` and a `fbcore_<x>_version()`; add it to
   every `assert_v1*_types!` list its ABI level covers (a v1.2 core is in all three); extend the
   unit tests (abi minor, a garbage image refused, NULL handles). A core that is the first of a
   new ABI revision also needs that revision's assert macro.
4. **Header.** Add `rust/fbcore/cbindgen/<x>.toml` (functions only; exclude every shared type)
   and its section in `scripts/gen-header.sh`. The first core of a new revision also gets a
   types-only config (`v11-types.toml`, `v12-types.toml`) and a "first core present" loop.
   Regenerate, then `--check`, the two iOS builds and `check-symbols.sh`, as in steps 3–5 of
   re-pinning.
5. **Golden.** Vendor a free test ROM in `test-roms/<system>/` with its licence and a README row.
   A homebrew ROM also carries its SDK's libraries; list their notices (Pear:
   `test-roms/nds/NOTICE`). Name the file so its title doesn't clash with another seeded ROM
   (Pear's `hello.nds` became `pear-hello.nds`). Mark the extension binary in `.gitattributes`.
   Put the same hash in `golden.rs` and `CoreTests.swift`, checked against the core's own
   golden or known-good picture.
6. **Bundling.** `project.yml`: the Debug `TestROMs` copy and the unit-test resources.
   `LaunchArguments.swift`: the seed list.
7. **Swift.** The `Fruit` case and its switches in `FruitCore.swift`, a `<X>Core.swift` wrapper,
   and every other exhaustive switch the compiler finds (`StateSlotTile.slotAspect`,
   `OverlayLayout.make` plus the fruit's two layouts, Pause's action buttons, the Play top
   bar). Settings › About gets the core version. For Licences, add the core's repo to
   `licences/notes.toml` (`[cores]` and `[core-credits]`, plus any `include_*` data under
   `[data]`) and run `scripts/gen-licences.py` (the command is in ci.yml); Android's copy of
   notes.toml gets the same lines. Re-pinning a core reruns it too. The 16 px `sprite-<x>`
   (day and night) comes from the core repo's branding; the Basket icon usually exists already.
   Remove the fruit's `GrowingFruit` tile.
8. **Tests.** A `<X>Tests.swift` for the fruit's rules, the fruit in `OverlayLayoutTests`'
   placement lists, and a `test<X>Tour` in `ScreenshotTour.swift` (every test in the UI-test
   target runs in the FruitBasketScreenshots scheme, so nothing else joins it).
9. **Docs.** A UI-SPEC section for the fruit (the Android twin builds from it),
   CORE-ABI's linked table, the pins table above, README, WORKING-NOTES' lists,
   and CONTRIBUTING.md.
10. **Land.** CI green on the branch; the Mac runs the full tour on the branch head; the shots go
    for review. Then main fast-forwards, a `MARKETING_VERSION` bump (the release's
    number) in its own commit, and a TestFlight build through `release.sh` on the Mac, with
    approval there.

## Before each release

- [ ] `main` is green (CI, or the Mac's local runs of both schemes).
- [ ] `PrivacyInfo.xcprivacy` still lists every required-reason API in use (UserDefaults
      CA92.1, file timestamps C617.1). Add any new ones (disk space, boot time, …).
- [ ] No test ROMs or commercial ROMs in the app bundle (the script checks `TestROMs/`).
- [ ] Screenshot tour green on main's head (FruitBasketUITests/ScreenshotTour, all 7 tests, a
      freshly erased simulator, nothing else building on the Mac). The shots are reviewed.
      Compare them with the previous release's. See WORKING-NOTES for the tour's flake history.
- [ ] **No pushes to fruit-basket-ios while the tour runs.** CI runs on the same Mac, so a push
      starts a job mid-tour, and the timing waits fail (0.6.0's first pre-release tour went 4/7
      that way). Hold commits locally until the Mac reports.
- [ ] App icon: the placeholder basket mark until replaced.

## CI (when cloud signing is proven)

`testflight.yml` is manual only and in the `testflight` concurrency group. It decodes
`ASC_KEY_P8` to a temp file, runs `scripts/release.sh`, keeps the logs, and deletes the key
file. The key in the secrets must be the **Admin** key, as for local releases.

**CI never changes keychains.** Several runners share the Mac's user account.
Default-keychain and search-list settings are user-wide, so
changing them from one job would change signing for the others. A killed job would also leave
the personal keychain setup changed.

The runner's launchd context can't use the login keychain (`osxkeychain: -25308`, found by the
M0 probe). So CI works only if Xcode's cloud signing can archive and export with the API key and
no local signing identity. To find out, once the key exists, run the workflow once:
- If the archive fails with a signing error, the job says so. Keep releasing locally.
- If it uploads, CI becomes a supported path. Update this file.

## Troubleshooting

- **Export fails with "You haven't been given access to cloud-managed distribution
  certificates"**: the API key isn't **Admin**. Create an Admin key and re-run; Xcode then
  creates the Distribution certificate and App Store profile itself.
- **"No Accounts" / "No signing certificate"**: the key path or IDs are wrong, the key isn't
  Admin, or (in CI) cloud signing isn't enough. Use the local script.
- **Distribution signing can't find a profile for the bundle ID**: check that the explicit App
  ID is registered. Development builds hide this, because the wildcard profile covers them.
- **Upload rejected for a missing icon or privacy manifest**: re-run `scripts/gen-app-icon.py`,
  and check that `App/Resources/PrivacyInfo.xcprivacy` is in the app (the script checks).
- **"The bundle version must be higher"**: two builds landed in the same minute, so set
  `BUILD_NUMBER` higher by hand.
