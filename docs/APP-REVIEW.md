# App Review notes and privacy answers (draft)

A draft for App Store Connect's "Notes for review" and App Privacy. Internal TestFlight builds
don't need Beta App Review; these notes matter for external testing and the App Store. Review
them before submitting.

## Notes for review

> Fruit Basket is a player for Game Boy Advance and NES games that the user already owns.
>
> **No games are included or offered.** The app ships with no ROMs, links to no ROM sources,
> and has no store or catalogue of games. Users add their own legally obtained game files
> (.gba, .nes, or a .zip containing one) from the Files app with the system document picker,
> or by placing them in the app's folder in Files. Until they do, the Library shows "Add your
> games".
>
> **Emulation is built in and runs locally.** Two interpreters compiled into the app
> (Strawberry for GBA, Crabapple for NES) run the user's files in-process. There is no JIT, no
> dynamic code generation and no downloaded code. The cores are pure, statically linked Rust,
> and the GBA core uses its own high-level BIOS replacement, so no Nintendo BIOS file is needed
> or bundled. The app has no networking at all.
>
> **Guideline 4.7.** Since the 2024 update, 4.7 allows retro game console emulator apps. Fruit
> Basket offers no game downloads of any kind. The "Basket" tab lists the systems built into
> this version, and "still growing" entries for future versions. Those entries download
> nothing; new systems arrive only as App Store updates.
>
> **To try it:** test ROMs aren't included in the build. Freely licensed homebrew works, for
> example the MIT-licensed `hello.gba` from github.com/jsmolka/gba-tests (ppu/) or
> `AccuracyCoin.nes` from github.com/100thCoin/AccuracyCoin. Save the file to Files, open
> Fruit Basket › Add your games, and pick it. Controllers (MFi, Xbox, DualSense) are supported;
> Menu pauses.

### Points a reviewer may raise

- **Copyright / piracy (5.2.2):** we don't distribute or point to copyrighted games, and the
  app has no feature for obtaining them. Importing works only with files the user already has.
- **Nintendo trademarks:** the app name and UI never use "Nintendo", "Game Boy" or console
  artwork in the icon or screenshots. Console names appear only as plain compatibility labels
  ("GBA", "NES"), and the First-run copy says "Game Boy Advance or NES games" descriptively.
  Keep store screenshots free of commercial game footage; use the homebrew test ROMs.
- **Minimum functionality (4.2):** full emulation, save states, rewind, controller support,
  and a library with play history.

## Privacy label

App Store Connect › App Privacy:

- **Data collection:** "No, we do not collect data from this app."
- **Data Not Collected.** No analytics, crash reporting SDK, advertising, accounts, or
  networking. Play history, covers and saves stay on the device, inside the app's container
  and its Files folder.
- **Tracking:** none (`NSPrivacyTracking` is false in PrivacyInfo.xcprivacy).

## Age rating answers (draft)

All "None", except possibly **"Unrestricted web access: No"** and **"Gambling: No"**. The app
has no content of its own. The questionnaire asks about content the developer provides, and
user-imported games aren't developer-provided. Expected rating: **4+**. Apple may ask about
emulator content; answer that the app ships no games.

## Export compliance

`ITSAppUsesNonExemptEncryption = NO`: the app performs no encryption. Save-state files use
compression only, and the ROM hashing (SHA-1) is for identification, which is exempt.
