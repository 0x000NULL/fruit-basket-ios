# Releasing Fruit Basket to TestFlight

**Supported path:** `scripts/release.sh`, run on the Mac from a normal logged-in Terminal. It
builds the core, archives Release, checks the archive, then signs and uploads. Signing is
automatic: Xcode uses an App Store Connect API key to create or reuse the distribution
certificate and profiles, and the login keychain (available in a GUI session) holds them. The
script never touches the keychain.

**CI** (`.github/workflows/testflight.yml`) runs the same script. It counts as supported only
once cloud signing is proven on the runner (see the end of this file). Until then, use the
script.

- Bundle ID: `net.ethanaldrich.fruitbasket`
- Team: `BA256NPZGA`
- Version: `MARKETING_VERSION` in `project.yml` (0.1.0), or `--marketing X.Y.Z`
- Build number: the UTC timestamp `YYYYMMDD.HHMM`, so local and CI builds always increase.
  Override it with `BUILD_NUMBER`.

## One-time setup

1. **App ID.** In Certificates, Identifiers & Profiles, check that `net.ethanaldrich.fruitbasket`
   exists as an explicit App ID. Automatic signing creates it on the first archive if not. No
   capabilities are needed.
2. **App record.** In App Store Connect › Apps › **+** › New App:
   - Platform iOS, name **Fruit Basket**, primary language English (U.S.).
   - Bundle ID `net.ethanaldrich.fruitbasket`, SKU e.g. `fruitbasket-ios`.
   - User access: Full.
3. **API key.**
   - App Store Connect › Users and Access › Integrations › App Store Connect API › Team Keys
     › **+**. Name it `fruit-basket-ci`.
   - Access: **App Manager**. This is the lowest role that can upload builds and let Xcode
     manage signing.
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

   It checks that the key file signs, that App Store Connect accepts the key (the IDs match and
   the key isn't revoked, with the role enough), and that the app record for
   `net.ethanaldrich.fruitbasket` exists. The API calls are read-only.

5. **Internal testers.** In App Store Connect › the app › TestFlight › Internal Testing, create
   a group (e.g. "Internal") and add yourself. Internal builds need no Beta App Review.
6. **App Privacy** (App Store Connect › the app › App Privacy): answer per
   [APP-REVIEW.md](APP-REVIEW.md#privacy-label): *Data Not Collected*.
7. **Export compliance.** `ITSAppUsesNonExemptEncryption` is `NO` in Info.plist, so builds
   skip the encryption question.
8. **Repository secrets** (`0x000NULL/fruit-basket-ios` › Settings › Secrets and variables ›
   Actions):
   - `FB_DEPS_TOKEN` is needed now by CI: a fine-grained PAT, Contents: read on
     `GBA_Emulator` and `crabapple`.
   - `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_P8` are needed only for the CI workflow. For the
     last one: `base64 -i AuthKey_<KEYID>.p8 | gh secret set ASC_KEY_P8 -R 0x000NULL/fruit-basket-ios`.

## Cutting a build (supported: local)

On the Mac, in Terminal:

    cd ~/src/fruit-basket-ios
    git pull --ff-only
    scripts/release.sh                     # or: scripts/release.sh --marketing 0.2.0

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

## Before each release

- [ ] `main` is green (CI, or the Mac's local runs of both schemes).
- [ ] `PrivacyInfo.xcprivacy` still lists every required-reason API in use (UserDefaults
      CA92.1, file timestamps C617.1). Add any new ones (disk space, boot time, …).
- [ ] No test ROMs or commercial ROMs in the app bundle (the script checks `TestROMs/`).
- [ ] Screenshot tour green (FruitBasketScreenshots scheme). Compare it with the previous
      milestone's shots.
- [ ] App icon: the placeholder basket mark until replaced.

## CI (when cloud signing is proven)

`testflight.yml` is manual only and in the `testflight` concurrency group. It decodes
`ASC_KEY_P8` to a temp file, runs `scripts/release.sh`, keeps the logs, and deletes the key
file.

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

- **"No Accounts" / "No signing certificate"**: the API key's role is below App Manager, the
  key path is wrong, or (in CI) cloud signing isn't enough. Use the local script.
- **Upload rejected for a missing icon or privacy manifest**: re-run `scripts/gen-app-icon.py`,
  and check that `App/Resources/PrivacyInfo.xcprivacy` is in the app (the script checks).
- **"The bundle version must be higher"**: two builds landed in the same minute, so set
  `BUILD_NUMBER` higher by hand.
