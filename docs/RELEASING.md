# Releasing Fruit Basket to TestFlight

Builds are archived, signed and uploaded by `.github/workflows/testflight.yml` on the
self-hosted Mac runner (`[self-hosted, macOS, ARM64, ios]`). Signing is automatic. Xcode uses
an App Store Connect API key to create or reuse the distribution certificate and profiles in the
cloud, so nobody exports certificates by hand.

- Bundle ID: `net.ethanaldrich.fruitbasket`
- Team: `BA256NPZGA`
- Version: `MARKETING_VERSION` in `project.yml` (0.1.0), or the workflow's `marketing_version`
  input
- Build number: the workflow's run number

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
     manage cloud signing. Admin also works, but it's broader than needed.
   - Download the `.p8` (it can only be downloaded once). Note the **Key ID** and the
     **Issuer ID** shown above the key list.
4. **Repository secrets** on `0x000NULL/fruit-basket-ios` (Settings › Secrets and variables ›
   Actions):

   | Secret | Value |
   |---|---|
   | `FB_DEPS_TOKEN` | fine-grained PAT, Contents: read on `GBA_Emulator` and `crabapple` (also needed by CI) |
   | `ASC_KEY_ID` | the Key ID |
   | `ASC_ISSUER_ID` | the Issuer ID |
   | `ASC_KEY_P8` | the .p8 file, base64: `base64 -i AuthKey_XXXX.p8 \| pbcopy` |

   Or with the GitHub CLI: `base64 -i AuthKey_XXXX.p8 | gh secret set ASC_KEY_P8 -R 0x000NULL/fruit-basket-ios`.
   Then delete the local .p8, or keep it in a password manager.
5. **Internal testers.** In App Store Connect › the app › TestFlight › Internal Testing, create
   a group (e.g. "Internal") and add yourself. Internal builds need no Beta App Review.
6. **App Privacy** (App Store Connect › the app › App Privacy): answer per
   [APP-REVIEW.md](APP-REVIEW.md#privacy-label): *Data Not Collected*.
7. **Export compliance.** `ITSAppUsesNonExemptEncryption` is `NO` in Info.plist, so builds
   skip the encryption question.

## Cutting a build

1. Make sure `main` is green (CI, or the Mac's local runs while CI is still red).
2. Actions › **testflight** › Run workflow. Optionally set `marketing_version` (e.g. `0.2.0`);
   leave it blank to keep `project.yml`'s.
3. The job:
   - checks that the secrets and the Metal Toolchain are present
   - builds `FBCore.xcframework` (symbol guard included) and runs xcodegen
   - archives Release with build number = run number
   - checks that no test ROMs ended up in the app
   - exports with `scripts/ExportOptions.plist` and uploads
4. App Store Connect takes 5–30 minutes to process the build. Then it shows in TestFlight for
   the internal group. Install it with the TestFlight app on the device.

The logs (`archive.log`, `export.log`) are kept as a run artifact for 14 days.

## Signing on the runner

The runner runs as the Mac's user inside launchd, where the login keychain isn't usable
(`osxkeychain: -25308`, found by the M0 probe). The workflow does the following:
1. Creates a temporary keychain, unlocked for the job, and makes it the default.
2. Signs into it with `-allowProvisioningUpdates` and the API key.
3. In an `always()` step, restores the previous default keychain and search list, deletes the
   temporary keychain, and removes the decoded `.p8`.

If a run is killed so hard that the cleanup step doesn't run, check on the Mac:

    security default-keychain -d user      # should be …/login.keychain-db
    security list-keychains -d user

To restore by hand: `security default-keychain -d user -s ~/Library/Keychains/login.keychain-db`.

## Before each release

- [ ] `PrivacyInfo.xcprivacy` still lists every required-reason API in use (UserDefaults
      CA92.1, file timestamps C617.1). Add any new ones (disk space, boot time, …).
- [ ] No test ROMs or commercial ROMs in the app bundle (the workflow checks `TestROMs/`).
- [ ] Screenshot tour green (FruitBasketScreenshots scheme). Compare it with the previous
      milestone's shots.
- [ ] App icon: the placeholder basket mark until replaced.

## Troubleshooting

- **"No Accounts" / "No signing certificate"**: the API key's role is below App Manager, or
  `-allowProvisioningUpdates` is missing.
- **"errSecInternalComponent" during codesign**: the temporary keychain is locked. It is
  unlocked for 3600 s; a longer archive needs a bigger `set-keychain-settings -t`.
- **Upload rejected for a missing icon or privacy manifest**: re-run `scripts/gen-app-icon.py`;
  check `App/Resources/PrivacyInfo.xcprivacy` is in the app target (it sits in App/Resources).
- **Build number already used**: the workflow uses the run number, so re-running the same run
  reuses it. Start a new run instead.
