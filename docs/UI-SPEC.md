# Fruit Basket for iOS — UI spec

The screens the app ships, taken from the mobile mockups in
[`design/fruit-basket-mobile.zip`](../design/fruit-basket-mobile.zip) and the survey in
[`exploration/mockups-ui-spec.md`](exploration/mockups-ui-spec.md). Where this spec and a mockup
disagree, this spec wins. Where this spec says nothing, follow the mockup.

The Android twin (`fruit-basket-android`) uses this spec as its source of truth too, so an edit
here changes both apps. See [WORKING-NOTES](WORKING-NOTES.md#the-android-twin).

To view the mockups, unzip them into the gitignored `design/mockups/` folder:

    unzip design/fruit-basket-mobile.zip -d design/mockups

The file references below (`Main.dc.html:41`) point into
`design/mockups/fruit-basket-mobile/source/project/`.

**Scope.** One app with five fruits built in: **Strawberry** (GBA, "No. 2"), **Crabapple** (NES,
"No. 7"), **Mulberry** (SNES, "No. 8"), **Olive** (GB / GBC, "No. 9") and **Pear** (DS,
"No. 10"). §1–§10 were written for the first two, and their rules apply to all five. Olive and
Mulberry add the rules in §11 and §12, specced from the phone mocks in
`docs/mocks/mulberry-olive/`; Pear adds §13, which has no mock. The first four shipped together
from TestFlight 0.2.0 on; Pear joined in 0.5.0, Fig in 0.6.0, and Plum, Cherry, Kiwi, Durian and Coconut
in 0.8.0 (§15-§19). There is no Pomegranate/PS2 anywhere in
the app: not in the filter chips, the Basket,
the covers or the copy. The `Pomegranate-*` mockups are not used. Apps can't download code on the
App Store, so nothing is installed or updated from inside the app. The Install, Update all,
Updating and Download stopped screens are dropped.

## 1. Ground rules

### 1.1 Tokens

`ds/fruit-basket/tokens.json` inside the mockup zip (the **mobile** token set) is the source of
truth. It is copied into the app as `App/Resources/tokens.json` and turned into a Swift
`Tokens` namespace (colours per theme, type styles, spacing, radii, borders, control sizes). Do not
take values from `fruit-basket/basket-ui/tokens.json`. That is the desktop set, and it drifts
(panel, rule, night muted).

- **Themes.** Paper (default) and Night. The app follows the system appearance, unless Settings
  overrides it. Both the launcher and the in-game chrome use the theme. The game shelf and the
  Pause sheet are always panel-night (`#1C1B19`), as in the mockups.
- **Colours** come from the token names (`bg`, `panel`, `card`, `ink`, `muted`, `rule`, `seed`,
  `faded`, `scrim`, `on-seed`, `on-cover`, `sprite-*`, `cover-01…12`). Raw hex in a view is a bug.
  - The Night badge in `Launcher-Night.dc.html:88` uses `#141414` on seed. Use the `on-seed`
    token (`#F4EFE3`) instead.
  - `seed` is for points and small type only, never a fill (badges are the one exception, as in
    the tokens).
- **Type.** Use the token styles by name.
  - Display: Archivo 800, width 72%, uppercase.
  - Labels and buttons: Archivo 700/600.
  - Reading: Source Serif 4.
  - Data: IBM Plex Mono.
  - In-game: Silkscreen, in multiples of 8 pt only, with no smoothing beyond what the font does.
  - Off-scale sizes used by the comps (44 and 52 pt headings, 9 pt Turbo labels) get named
    constants beside the tokens (`Tokens.Type.heroL`, `.heroXL`, `.turbo`) rather than literals.
- **Shape.** Every corner is square (`radius-none`) except the badge (9), pad-key (7) and round
  (50%). The cartridge clip-path and the L/R asymmetric radii (4/18) are shapes in code, named
  `CartridgeShape` and `ShoulderShape`.
- **Touch target.** At least 44 pt (`control-44`) for anything tappable, even when the visible
  control is smaller (chips are 34–36 pt; pad the hit area).

### 1.2 Fonts

All four families are bundled in the app (`App/Resources/Fonts/`, listed under `UIAppFonts`). None
load from the network.

| Family | Files | Licence |
|---|---|---|
| Archivo | variable font (wght + wdth axes) | OFL 1.1 |
| Source Serif 4 | variable font | OFL 1.1 |
| IBM Plex Mono | Regular, Medium | OFL 1.1 |
| Silkscreen | Regular, Bold | OFL 1.1 |

Each licence file goes beside the fonts and is listed in Settings › About › Licences (through
`licences/fonts.json`, see About below).

### 1.3 Layout and safe areas

The mockups are drawn at 390×844 / 844×390 (iPhone 14/15). The app lays out against the **actual
safe area**, not those numbers.

- **Portrait.** The top inset comes from the safe area (the mockups' 52–56 pt). The gutter is 16 pt
  (`space-16`). There is a 3 pt ink rule (`border-heavy`) under the header. The tab bar is 84 pt
  including the home-indicator inset. Sheets pad 34 pt at the bottom (the safe-area bottom).
- **Landscape: inset both sides.** Every landscape screen applies `safeAreaInsets.left` *and*
  `.right` (plus at least 12 pt of its own) to every edge control. The phone can be rotated either
  way, so the camera cutout can be on either side. This fixes `Strawberry-Play-Land`, whose d-pad
  sits 12 pt and FF/R 20 pt from the edge, under the cutout. Concretely:
  - The d-pad and left-side buttons are placed at `max(safe.left, 12) + offset`; face buttons
    and right-side buttons mirror that on the right.
  - The landscape Pause panel keeps its `16 44 16 20` padding, but the trailing 44 becomes
    `max(safe.right, 20) + 24`.
  - The game picture is centred in the safe area.
- Supported orientations: portrait, landscape left and landscape right (no upside-down). The
  launcher tabs are portrait-first, but they must not break in landscape (they reflow to a wider
  grid). Play and Pause have dedicated landscape layouts.
- Dynamic Type: reading text (Source Serif) and `ui` text scale. Display and label styles are
  capped at 1.3×. In-game Silkscreen does not scale.

### 1.4 Integer scale (device pixels)

The game picture is scaled by a whole number of **device pixels**, not points:

```
availW, availH = safe-area size of the game region × UIScreen.nativeScale   (device px)
scale          = max(1, floor(min(availW / nativeW, availH / nativeH)))
picture        = (nativeW × scale, nativeH × scale) device px
               = that ÷ nativeScale in points, centred and snapped to whole device pixels
```

- Native sizes come from `FbInfo` (GBA 240×160, NES 256×240). Pixels are square, with no 8:7 PAR.
- Expected on @3x 6.1" phones (iPhone 14/15): GBA 4× portrait (320×213 pt), GBA 6× landscape
  (480×320 pt), NES 4× in both orientations. On @2x devices the factors are smaller. That is
  correct, not a bug.
- On 6.3"+ phones (iPhone 17, 402 pt wide = 1206 px) GBA portrait is **5×** (400×267 pt), because
  1206 px holds five 240 px columns. Landscape stays 6× GBA and 4× NES. Also correct.
- The mockup's 7× GBA landscape ignored the camera-cutout inset. With the symmetric inset (§1.3)
  the controls take the margins, and the landscape factor is whatever clears them (§4.2).
- The "Integer · N×" label in Pause shows the factor actually in use.
- **Fill** (the other choice under Screen) scales to the largest aspect-correct size that fits,
  with nearest-neighbour sampling. Both modes use nearest-neighbour; there is no smoothing filter
  in v1.
- The game region in portrait is the space between the top bar and the touch controls. In
  landscape, Integer mode uses the widest centred region that no control covers (§4.2); Fill
  uses the whole safe area. If a controller is connected the controls are hidden, and the game
  region grows to the full safe area.

## 2. Navigation map

```
Launcher (TabView: Library · Basket · Settings)
 ├─ Library ──(cover tap)──────────▶ Game sheet ──Continue──▶ Play
 │    │                                 └─ facts "Library ›" ▶ Fruit library (push)
 │    ├─ Continue card ▶ Play (direct)
 │    ├─ filter chips All / Strawberry / Crabapple (filter the grid in place)
 │    ├─ "Recent · Covers" ▶ Sort and view (sheet)
 │    └─ (no games) ▶ First run ──"Add your games"──▶ Files importer
 ├─ Basket ──(fruit card)──────────▶ Fruit library (push)
 └─ Settings

Play ──Pause──▶ Pause (sheet / side panel) ──Quit to library──▶ back to where Play was opened
```

- **Play is a full-screen cover** (`fullScreenCover`), presented from whichever screen launched it.
  Quit dismisses it and returns there.
- **The fruit libraries are pushed** inside the Library or Basket tab's `NavigationStack`, so they
  get a **back button** (`‹ Library` / `‹ Basket`) in the top-left of their header, next to the red
  "01". This fixes the mockups, which have no way back. The swipe-back gesture works too.
- There are two ways into a fruit library: that fruit's card in the Basket catalogue, and the
  "Library ›" link in the Game sheet facts. The Library's filter chips never navigate.

## 3. Launcher screens

### 3.1 Library (`Main.dc.html`)

- **Header.** The Fruit Basket lockup (`fruit-basket-lockup.svg`, plus the night variant) and a
  44 pt Find button that expands into a search field (title, fruit, console, extension).
- **Filter chips** (36 pt): `All N`, `Strawberry N`, `Crabapple N`. A count of 0 still shows.
  - The chips are a single-select filter, as in the mockup. The selected chip is ink-filled with
    bg text, and the others are outlined. Tapping a chip filters the cover grid and the "All games
    · N" count in place. The default is All, and the choice persists with Sort and view.
  - Chips never navigate. Fruit libraries are reached from the Basket and the Game sheet (§2).
- **Continue card** (if anything has been played): panel fill, 2 pt border, 52×64 cover, title
  (`name-s`), "Strawberry · today", and a 48 pt play button. The play button and the card both
  **launch the game directly** into Play, resuming from the autosave state if there is one.
- **"All games · N"** with a `Recent · Covers` link (shows the current sort and view) that opens
  Sort and view.
- **Cover grid.** Two columns (wider in landscape), tiles 226 pt tall, a 16 pt column gap and a
  20 pt row gap.
  - A cover is box art if the user imported one, or otherwise a placeholder: a `cover-NN`
    colour chosen by a stable hash of the title, under a 135° hatch, with `GBA`/`NES` in
    `cover-system` and the title in `cover-title` (both `on-cover`).
  - The caption is a compatibility mark (`■■■■ Playable`, `■■■□ In-game`, and so on) when the
    fruit's compat list knows the game, followed by `· last played`.
  - The selected tile (keyboard or controller focus) gets a 3 pt outline at a 3 pt offset.
  - A tap opens the Game sheet. A long press shows a context menu: Play, Remove….
- **Tab bar.** Library · Basket · Settings, 84 pt, with a 3 pt active-tab underline. The Basket tab
  has **no badge** (nothing to install or update).
- **Empty** (no games at all): replaced by First run (§3.4).

### 3.2 Game sheet (`Launcher-Game.dc.html`)

A bottom sheet (the large detent, about 690 pt) over `scrim`, with a grabber and a Close link.

- 112×150 cover. Eyebrow `GBA · Strawberry` / `NES · Crabapple`. Title at 40 pt (`title-xl`).
  Compatibility line "■■■■ Playable — from Strawberry's compatibility list" (omitted if the game
  is unknown).
- **Continue** (56 pt, primary): **dismisses the sheet and launches the game in Play**, resuming
  from the autosave state if there is one, otherwise booting from the battery save. If the game
  has never been played, the label reads **Play**. This fixes the mockup's dead button.
- Secondary row: `Saves · N` (lists the four state slots plus the `.sav`; load or delete) and
  `Settings…` (per-game: Integer/Fill override, Turbo defaults, NES cheats).
- `Remove`, as a muted link: confirmation, then delete the ROM. A second checkbox, "Also delete
  saves and states", is off by default.
- **Facts.**
  - Last played; Play time.
  - Dump: "Verified · matches No-Intro", or "Unverified" when the hash isn't in the fruit's dump
    list. The lists are bundled data.
  - File: the path relative to the app's Documents folder, e.g.
    `Strawberry/games/advance-wars.gba`.
  - Controls: "Touch · or [controller name] when connected".
  - Fruit: "Strawberry · `Library ›`". The link dismisses the sheet and pushes that fruit's
    library (§5) on the Library tab's stack.

### 3.3 Sort and view (`Launcher-Filter.dc.html`)

A sheet (medium/large detent, about 640 pt).

- Sort radios: Recent / A–Z / Most played.
- View segmented control: Covers / List. List rows are 64 pt: cover thumbnail, title, fruit ·
  last played.
- Show checkboxes: "Unverified dumps" (on by default) and "Games that only reach menus" (on by
  default).
- `Show N games` (52 pt primary) applies and dismisses. The count updates live.
- The choices persist in `UserDefaults`.

### 3.4 First run (`Launcher-FirstRun.dc.html`)

Shown in the Library tab when no games exist.

- Three dashed placeholder tiles (`rule` colour), as in the mockup.
- Heading **"Add your games"** at 44 pt.
- Body (`body`, max 46ch): "Pick Game Boy Advance or NES games from Files. They're copied into
  Fruit Basket and show up here on their own."
- Primary button **"Add your games"**, which opens the Files importer (§6).
- Below it, **"Built in · 2"** lists Strawberry (GBA · `.gba`) and Crabapple (NES · `.nes`) with
  their 16 px sprites. Each row pushes that fruit's library. There are no sizes and no install
  buttons.
- The mockup's "Install a fruit from the basket…" copy, "Open the basket" button and "Ready to
  install" list are dropped.

### 3.5 Basket (`Launcher-Basket.dc.html`) — catalogue

The Basket is a catalogue of the fruits that ship in the app, plus the ones still growing. It
never installs or updates anything.

- **Dropped:** the `UPDATE ALL · 1` button and its dot, the Install button, "update ready", and
  the tab badge.
- Find field, placeholder "Fruit, console or .ext". It filters both sections.
- **"Built in · 2"** (was "In the basket · 3 / Installed"). One card per fruit:
  - Strawberry: `No. 2  GBA`, "Strawberry", `built in · core [VERSION]`.
  - Crabapple: `No. 7  NES`, "Crabapple", `built in · core [VERSION]`.
  - The core version is read from a build-time constant baked in by `fbcore`, which records the
    git rev and the crate version of each FFI crate.
  - Each card shows its game count, and tapping it pushes that fruit's library (§5). This is one
    of the two ways in, along with the Game sheet's "Library ›".
  - **Show in Library** toggle: hides a fruit's chip and games from the Library without deleting
    anything.
- **"Still growing · N"**: dashed tiles for fruits not in the app yet: Fig (PS1), Starfruit (N64),
  Mangosteen (GameCube), Mulberry (SNES), Olive (GB · GBC), Pear (DS · DSi), using their
  `*-icon-256.png`. Fruits leave the list as they ship: today only Fig, Starfruit and
  Mangosteen remain (§11, §12, §13). They are a static list compiled into the app. A tile tap shows a small
  "Still growing — it'll arrive in an app update" popover. Pomegranate is not listed.
- Updates arrive as App Store / TestFlight releases. Nothing in the UI talks about downloading.

### 3.6 Settings (no mockup; built from the token styles)

Grouped list, styled with `eyebrow` group labels and `ui` rows:

- **Appearance:** System / Paper / Night.
- **Play:** default Screen (Integer / Fill), haptics on touch controls, show FPS in the top bar,
  touch-control opacity, and **Frame queue** (§7).
- **Controllers:** connected controller name, and "Hide touch controls when a controller connects"
  (on).
- **Storage:** "Open in Files" (shows how to find Fruit Basket in Files), and the space used by
  games, saves and states.
- **About:** app version and build, core versions, Licences.
- **Licences** shows the generated `notices.json` (schema 1), one section per kind in this
  order: **Fruit Basket** (the app, then the 13 cores), **Rust standard library**,
  **Libraries** (every linked crate), **Data** (compiled-in data, a credit line only),
  **Fonts**, and on Android **Maven libraries** (one row per group id, listing each module and
  its version). A row is the name with the licence shipped. Opened, it shows its facts, then
  the copyright lines, the credit, each licence text in full, and each NOTICE under a "Notice"
  eyebrow. The facts, in this wording: "Version 1.3.3" (or "Versions 0.8.9, 0.9.1"; none when
  the entry has no version); "Licence: <SPDX expression>", plus ", used under <chosen>" when
  the shipped licence is a choice from it; for crates and data only, "Used by every core" when
  all 13 link it, "Used by the app" for a crate no core links, else "Used by" and the cores'
  names. Debug builds add the test-ROM credits at the end. `scripts/gen-licences.py` (in this repo; Android carries
  a byte-identical copy) writes the file from `cargo metadata` for the release targets plus
  `licences/` (`notes.toml`, `extra/`, `std.json`, `fonts.json`); CI fails when a linked crate
  has no text, a compiled-in data file isn't acknowledged, or the file is out of date.

### 3.7 Night (`Launcher-Night.dc.html`)

Not a separate screen: every launcher screen re-skinned with the night token values. Uses the
night lockup and night sprites. The badge fix in §1.1 applies.

## 4. Play, Pause and toasts

The two fruits share one Play/Pause implementation, parameterised by the fruit. The table records
where they differ.

| | Strawberry (GBA) | Crabapple (NES) |
|---|---|---|
| Top-bar right toggle | Fast-forward (2×) | Rewind (hold) |
| FPS label | "59.7 fps" | "60.1 fps" |
| Shoulders | L, R | none |
| Face buttons | A, B | B, A, each with a Turbo toggle |
| State slot aspect | 3:2 | **16:15 in portrait and landscape** |
| Pause title | `STRAWBERRY` + `No.2` | `CRABAPPLE` + `No.7` |

### 4.1 Play, portrait (`Strawberry-Play`, `Crabapple-Play`)

- **Top bar** (just below the safe-area top): Pause button, then "[game] · 59.7 fps" (FPS only if
  enabled in Settings), then the FF or Rewind toggle.
- **Game region** per §1.4. On iPhone 14/15 that gives GBA 320×213 pt and NES 341×320 pt.
- **Touch controls** (sizes in points, from the mockups; positions are relative to the bottom
  safe area, not absolute y values):

| | GBA | NES |
|---|---|---|
| D-pad | 156, arms 48 wide | 150 |
| Face | A/B 76 circles in a 170 box, A upper-right | B over A, 72 each, Turbo toggle 28 tall under each |
| Shoulders | L/R 112×44, `ShoulderShape` | — |
| Select/Start | 36 tall, gap 24, centred | 36 tall, centred |

  - The d-pad supports diagonals (eight-way, with a 22° dead band between directions) and sliding
    between directions without lifting.
  - Multi-touch: any number of buttons can be held together.
  - Optional haptic (`UIImpactFeedbackGenerator(.light)`) on press.
- **Toast** at the bottom: "save written · HH:MM" when a battery save is flushed. NES Rewind shows
  "rewind · last N seconds kept".

### 4.2 Play, landscape (`*-Play-Land`)

The safe-area rule in §1.3 applies to every control.

- **GBA:** game region centred, typically 6× on 6.1" phones (480×320 pt). L/R 104×40 at the top
  corners, d-pad 120, A/B 62 in a 124×136 box. Bottom-left: Pause + Select. Bottom-right: Start + FF.
- **NES:** game region centred, typically 4×. D-pad 150, B/A on the right. Pause + Rewind at the
  top-left. Select/Start along the bottom.
- **Integer mode: the controls never cover the picture.** The landscape factor is the largest
  that clears the real control frames. The picture is centred, and its half-width is limited by
  the innermost control on each side (`OverlayLayout.clearRegion`).
- **Fill mode may overlap the controls.** The player chose it explicitly, so the controls draw over
  the picture at 75% opacity (later, the Settings opacity).

### 4.3 Pause, portrait (`Strawberry-Pause`, `Crabapple-Pause`)

Bottom sheet, 520 pt plus the bottom safe area, `#1C1B19` (panel-night) fill, 2 pt top border.
Emulation is paused and audio muted while it is up.

- Silkscreen fruit name (16 pt) plus "No.N" in seed.
- **Resume** (52 pt).
- 2×2 grid of 48 pt buttons: **Save state** (→ Saved toast), **Load state…** (highlights the
  slots for picking), **Fast forward 2×** / **Rewind**, **Controls…** (Turbo, layout opacity,
  haptics).
- **4 state slots.** Each holds a thumbnail of the framebuffer at save time, at the fruit's slot
  aspect (GBA 3:2, NES 16:15). A filled slot has a 2 pt border; an empty one is dashed. Tap a slot
  to select it as the target for Save/Load. Long press to delete.
- **Screen** segmented control (40 pt): `Integer · N×` / `Fill`, with N the live factor.
- **Quit to library** link, and the status ".sav written" (or "no battery save"). Quit writes the
  `.sav` if dirty and an autosave state, then dismisses Play.

### 4.4 Pause, landscape (`*-Pause-Land`)

Right-side panel, 460 pt wide plus the trailing safe area (§1.3).

- Button column 176 pt wide: Resume (48), then four buttons (44).
- States in a 2×2 grid. **Crabapple's slots are 16:15, the same as portrait.** The mockup's
  8:5 at `Crabapple-Pause-Land.dc.html:49` is a bug.
- Screen control (36 pt), then Quit.

### 4.5 Saved toast (`Strawberry-Saved`)

Laid over the game region after Save state: 54×36 thumbnail (NES 16:15: 38×36), "State N
saved", "HH:MM · replaced DATE" (or "new"), and **Undo**. Undo restores the slot's previous
contents. The toast lasts 4 s.

### 4.6 Controller connected (`Crabapple-Controller`)

When a `GCController` with an extended gamepad connects (and the Settings toggle is on):

- Touch controls hide. The game region grows (§1.4).
- A centred pill: "[controller name] connected · touch controls hidden", for 3 s.
- Footer hint: the Menu glyph with "Pause", and "tap the screen to show touch controls". Tapping
  the screen brings the controls back until the next controller input.
- Default mapping (`GCExtendedGamepad`), remappable in Controls…:
  - D-pad and left stick → d-pad.
  - Face buttons by position, Nintendo layout: east (`buttonB` on Xbox/PS) → A, south
    (`buttonA`) → B.
  - Left/right shoulder → L/R (GBA).
  - `buttonOptions` (View / Share / Select) → Start. Left-stick click (L3) → Select.
  - `buttonMenu` → **Pause** (opens the Pause screen; it is not Start).
- Applies to both fruits.

## 5. Fruit libraries (`Strawberry-Library`, `Crabapple-Library`)

Pushed screens on the dark shelf, opened from a fruit's Basket card or from the Game sheet's
"Library ›" link (§2). Never from the Library chips.

- **Header:** **back button**, then red "01", "Library", "N cartridges · Strawberry/games". Find
  appears when N > 0.
- **Shelf** (`#1C1B19`): 2-column grid of cartridges 96 pt tall, `CartridgeShape` (the clipped
  top-right corner). Empty: 6 dashed slots 112 pt tall, the first reading "Empty / add .gba files"
  (or `.nes`).
- **In the console** (the selected cartridge): game code (GBA header code; NES CRC32), 44 pt title,
  then facts: Status (compat), Last played, Saves ("Written beside the game as .sav.").
- Buttons: **Continue** (launches Play) and **Settings** (per-game settings, as in the Game
  sheet).
- `Add games…` opens the Files importer, filtered to that fruit's extensions. The footer reads
  "strawberry [core version]".
- **Crabapple, empty** (`Crabapple-Library`): 96 pt sprite, "Crabapple" at 52 pt, "Fruit Basket ·
  No. 7". Facts:
  - Games: "Crabapple/games · empty".
  - System program: "Not needed".
  - Saves: "Written beside the game as .sav."
  - Copy: "Add .nes files from Files, or drop them into Fruit Basket › Crabapple › games."
  - "Add games…" is the primary button.
- Strawberry's System program fact reads "Not needed — built-in BIOS" (HLE).

## 6. Files and storage

- The Documents folder is visible in the Files app (`UIFileSharingEnabled`,
  `LSSupportsOpeningDocumentsInPlace`):

```
Documents/
  Strawberry/games/   *.gba (+ .sav beside each)
  Crabapple/games/    *.nes (+ .sav beside each)
  States/<fruit>/<rom-sha1>/slot1..4.state + .png, auto.state
```

- **Importer:** `.fileImporter` with `allowsMultipleSelection`, accepting `.gba`, `.nes` and
  `.zip` (declared as exported/imported UTTypes). Files are **copied** into the fruit's `games/`
  by extension. A zip is unpacked app-side and its first `.gba`/`.nes` entry taken (the cores take
  raw bytes; see CORE-ABI). A duplicate name gets " 2", and so on.
- Files dropped into the folders directly through the Files app are picked up when the app becomes
  active (a rescan on `scenePhase == .active`).
- **Saves:** `.sav` beside the ROM. It is written when `sram_dirty` is set (checked once a second
  while playing) and on Pause. On Quit and on backgrounding it is written **unconditionally**,
  dirty or not, at the same moment as `auto.state`. That way a state that later fails to load
  never costs the battery save.
- **Autosave state** `auto.state` on Quit and on backgrounding. Continue resumes from it. If it
  fails to load (`FB_ERR_STATE`, e.g. after an app update changed the core's state version), the
  app **falls back silently to a cold boot from the `.sav`** and discards the stale `auto.state`.
  There is no alert.

## 7. Audio, timing and haptics

- `AVAudioSession` category `.ambient` (respects the silent switch) by default; Settings can switch
  it to `.playback`. Audio is 48 kHz stereo from `audio_read`.
- Emulation is paced by `CADisplayLink` at the core's `fps_num/fps_den`, falling back to frame
  skipping or doubling when the display rate differs (120 Hz ProMotion runs one core frame per two
  display frames).
- Fast-forward 2× runs two frames per tick and drops the extra audio. Rewind steps back through
  the app-side state ring (CORE-ABI, v1) while held.
- **Frame queue** (2026-10-13 for Starfruit, 2026-10-15 for Kumquat). A fruit whose frames
  vary a lot in cost opts in: Kumquat and Starfruit. Every other fruit keeps the lockstep loop
  above.
  - The emulation runs on its own thread, **ahead of the display**: it runs a frame whenever
    fewer than 2 finished frames are waiting, and waits otherwise. Each finished frame keeps its
    picture and its audio together.
  - The presenter takes one frame per owed tick at the core's rate (two under fast-forward,
    keeping only the first one's audio), shows its picture and only then feeds its audio to the
    output. An empty queue shows the last picture again. So the picture and the sound follow the
    display's clock, and a heavy frame is absorbed by the lead instead of stuttering.
  - Input is read when a frame starts, so the queue adds 1-2 frames of input lag.
  - A state load, a reset and the start of a rewind drop the waiting frames (their picture and
    sound belong to the old timeline). The rewind's own steps then go through the queue like
    frames, so the presenter paces them. Jobs (save, load, battery and memory-stick flushes) run
    on the emulation thread between two frames.
  - **Settings › Play › Frame queue: 2 / Off**, default 2. Off runs those fruits in lockstep
    for the lowest input lag, at the cost of stutter on heavy scenes. The row's footer: "Kumquat
    and Starfruit run two frames ahead of the screen so heavy scenes don't stutter. Off lowers
    input lag."
    It applies from the next game started. Android has the same row.

## 8. Not in v1

PS2/Pomegranate; in-app downloads of any kind; Updating and Download stopped screens; box-art
scraping; NTSC filter; Four Score; link cable; iPad-specific layouts (iPad runs the iPhone layout,
scaled).

## 9. Fixes over the mockups (checklist)

- [x] Landscape controls and the Pause panel respect `safeAreaInsets` on **both** sides (§1.3).
- [x] Crabapple landscape state slots are 16:15 (§4.4).
- [x] The fruit library screens have a back button (§2, §5).
- [x] Game sheet Continue launches the game (§3.2).
- [x] Integer scale is computed in device pixels (§1.4).
- [x] The Night badge uses `on-seed` (§1.1).
- [x] Silkscreen is bundled with the other fonts; nothing loads from Google Fonts (§1.2).
- [x] Basket is a catalogue; Install, Update all, Updating and Download stopped are gone (§3.5).
- [x] First run reads "Add your games" and opens the Files importer (§3.4).
- [x] All Pomegranate/PS2 content is removed.

## 10. Shipped in build 20261004.2122: differences from this spec

The first TestFlight build implements this spec except as listed here. Each item is an open item
in PLAN.md unless marked as a decision.

**Not built (no data or no UI yet):**
- **Compatibility and dump lists** aren't bundled. So there are no `■■■■ Playable` marks in
  captions or on the Game sheet (§3.1/§3.2), no "Dump: Verified · matches No-Intro" fact, and the
  Sort and view sheet has no Show toggles (§3.3). Cover captions show the last-played day.
- **Fruit libraries:** no Find. "In the console" shows Last played, Play time and Saves, not the
  game code or compat status (§5).
- **Settings:** no "show FPS" toggle (the top bar always shows fps) and no `.playback` audio
  option (audio is always `.ambient`). Extra beyond the spec: NES Turbo A/B defaults and
  touch-control opacity (§3.6).
- **No Zapper or Boktai solar-sensor UI.** The ABI calls exist but are unused. Cheats are in the
  Game sheet's Settings… (§3.2).
- **No user box art.** Covers are captured title frames (about 6 s into the first play) or the
  hatched placeholder.
- **Controllers:** keyboard keys aren't mapped to buttons.

**Decisions made while building (now part of the spec):**
- Landscape Integer mode uses the largest scale that clears the controls: GBA 6×, NES 4× on 6.1"
  phones; GBA portrait is 5× on 6.3"+ (§1.4, §4.2).
- **Keyboards and mice never count as a connected controller** (§4.6). Only an extended gamepad
  that isn't keyboard- or mouse-backed hides the touch overlay.
- **Largest text sizes:**
  - Pause scrolls.
  - The Game sheet opens at the large detent, with single-column facts and file paths that wrap
    at "/".
  - Library cover captions take two lines, and the tile grows.
- The app's App Store name is "Fruit Basket Emu"; the on-device name is "Fruit Basket".

**Known gaps:** pushed fruit libraries hide the navigation bar, so swipe-back is gone; the
"‹ Library/Basket" button works.

## 11. Olive (Game Boy / Color)

The phone mocks are the spec: Olive-Play, -Pause, -Library, -Play-Land and -Pause-Land in
`docs/mocks/mulberry-olive/`. The core is CORE-ABI v1.1. These are the rules that differ from
or add to the mocks.

- **Scale (2026-10-05):**
  - Portrait uses the largest integer fit, with no cap: **7×** on an iPhone 15 (373×336 pt),
    where the mock shows 6×.
  - Landscape is **7×**, not the mock's 8×. The mock's controls sat 30 pt from the edge,
    ignoring the cutout inset. With the symmetric inset (§1.3), 8× would put the picture under
    the A/B box, and Integer mode never lets the controls cover the picture (§4.2, the same
    ruling as GBA's 6×).
- **Aspect:** square pixels, a 10:9 picture. There's no TV option. State slots are 10:9.
- **Controls:**
  - Portrait has a 156 pt d-pad, A/B 76 pt in a 170 pt box (A upper-right), and Select/Start.
    No shoulders.
  - Landscape has a 150 pt d-pad and A/B 72 pt in a 168×160 box, with Pause + Select and
    Start + FF along the bottom.
  - Fast-forward 2× is in the top bar and in Pause, as for Strawberry. There's no rewind.
- **Palette:**
  - Monochrome games use four shades, lightest first: Pea soup (default) `9BBC0F 8BAC0F 306230
    0F380F`, Pocket `C4CFA1 8B956D 4D533C 1F1F1F`, Backlight `6FD1B0 3FA588 1E6A5A 0B3B33`,
    Paper `F0E8D8 B8B0A0 6E685C 181818`.
  - Pause shows a Palette row ("game boy games only") with "Use for every Game Boy game", and
    the portrait sheet is 600 pt tall.
  - Settings picks every game's palette. A game's own choice wins over the every-game one.
  - Color games keep their own colours: no palette row, and "its own colours" in the facts.
- **Library:**
  - Games are labelled GB or GBC from header byte 0x143.
  - The Olive fruit library has All / Game Boy / Color chips that filter in place, and GB/GBC
    cartridge labels.
  - The Olive still-growing tile is gone from the Basket.
- **Clock:** the cartridge clock (MBC3) follows the device: `set_rtc` runs after create and
  after every state load.
- **Audio:** silent until Olive's M5. That's expected.

## 12. Mulberry (Super Nintendo)

The phone mocks are the spec: Mulberry-Play, -Pause, -Library, -Play-Land and -Pause-Land in
`docs/mocks/mulberry-olive/`, plus Mulberry-Desk-Pause for the cartridge line. The core is
CORE-ABI v1.1 with a variable frame size. These are the rules that differ from or add to the
mocks.

- **Picture:**
  - The rectangle comes from the base size, 256×224 (239 with overscan). Hi-res (512 wide)
    and interlaced (448/478 lines) frames are drawn into the same rectangle, so a game that
    switches modes doesn't jump or rescale. The core packs each frame at its own width in one
    stable 512×478 buffer.
  - Covers taken from a hi-res frame are resampled to the base shape. State thumbnails are
    shown at 8:7 whatever the frame size.
- **Scale:** largest integer fit, uncapped, and Integer mode never lets the controls cover
  the picture (§4.2). On an iPhone 15:
  - Portrait is **4×**, as the mock shows.
  - Landscape is **4×**, not the mock's 5×. 5× is 1280 px (427 pt) wide, and the face
    diamond inside the symmetric inset (§1.3) leaves 398 pt between it and the d-pad; the
    height (372 pt above the home indicator) is also a few points short of 5×'s 373.
    A Pro Max gets more height, but the width limit is the same.
- **Aspect:** "8:7" (square pixels) is the default. "4:3 · TV" stretches the width by the
  core's `tv_par` (8/7) and keeps a whole-number vertical scale; the width is rounded to whole
  device pixels (4× is 1170×896 px). The result is 64:49 (≈1.31), not exactly 4:3: "4:3" is
  the nominal TV shape, and 224 visible lines are less than the full raster. Pause has the mock's Aspect row; Settings › Super Nintendo
  aspect sets the same preference.
- **Controls:**
  - Portrait has L/R 112×44 above the pads, a 156 pt d-pad, and the four faces at 60 pt in a
    184 pt diamond: X north, A east, B south, Y west. Select/Start are centred below.
  - Landscape has Pause + FF top left, L/R 136×44 below them, a 140 pt d-pad, the faces at
    52 pt in a 168 pt diamond, and Select/Start in the bottom corners, all inside the
    symmetric inset (the mock's 30–52 pt edges ignored the cutout).
  - Fast-forward 2× is in the top bar and in Pause, as for Strawberry. There's no rewind.
  - Controllers map by position, Nintendo layout: north → X, west → Y (CORE-ABI v1.1 bits
    10/11). v1.0 cores ignore those bits.
- **Cartridge line:** Pause shows "Cartridge" with `[CHIP] · battery save` from `cart_chip`
  ("SuperFX", "SA-1", "DSP-1", …), just the chip, just "battery save", or "no battery save".
  The portrait Pause sheet is 600 pt tall for the Aspect and Cartridge rows.
- **Files:** `.sfc` and `.smc`, loose or inside a zip. Copier headers are stripped by the core.
  Battery saves sit beside the game as `.srm` (named app-side); other fruits keep `.sav`.
- **Library:** No. 8, "SNES". The Mulberry still-growing tile is gone from the Basket.

## 13. Pear (Nintendo DS)

There is no phone mock for Pear; this section is the spec. The core is CORE-ABI v1.2
(`fb_pear_*`, [CORE-ABI.md](CORE-ABI.md) §5): one 256×384 frame with the **top screen in rows
0–191 and the bottom (touch) screen in rows 192–383**, and `fb_pear_screens` saying where each
screen is. The app places the two screens itself; the core never changes its frame.

- **Screens:**
  - **Portrait** stacks them as the frame does, top over bottom, touching, as one picture.
  - **Landscape** offers two arrangements, picked in Pause › "Screens in landscape":
    **Top large** (the default): the top screen large, the bottom screen to its right at half
    its scale (rounded up, so a 3× top keeps a 2× bottom), bottom-aligned so the touch screen
    sits under the right thumb; and **Side by side**: top then bottom, left to right, at one
    scale. The choice is remembered for every DS game.
  - Each screen is drawn from its own rectangle of the frame texture (a UV sub-rectangle), with
    the same nearest-neighbour blit as the other fruits. Integer mode gives every screen a
    whole-number scale counted in device pixels (§1.4) and centres the group; Fill takes the
    largest size that fits and keeps each screen's 4:3. Pixels are square (`tv_par` 1/1).
  - Find the touch screen by its `touch` flag, never by its index (CORE-ABI v1.2 rule f).
- **Scale on an iPhone 15:** portrait **4×** (each screen 1024×768 px; the stack is 512 pt
  tall, which is why the portrait controls fit in 200 pt). Landscape Top large is **3×** with a
  2× bottom screen (1280×576 px between the controls); Side by side is **2×**. Smaller phones
  get less; Fill is always there.
- **Stylus:** a touch on the bottom screen that no control claims goes to `set_touch`, in
  bottom-screen pixels (0–255, 0–191), mapped back through wherever the layout drew it. The
  touch controls keep only their own hit areas. One finger is the stylus (the first to land on
  the screen); it follows the finger, stays clamped to the screen's edge if it slides off, and
  lifts when the finger does. Only a change of pixel is sent (the core holds the last
  position). Pause and backgrounding lift it. The top screen takes no touches.
- **Controls:**
  - Portrait fits in 200 pt above the safe-area bottom, so nothing covers the bottom screen:
    a top row of L (88×40), Select, Start (72×36 each, centred) and R; below it a 132 pt d-pad
    at left 16 and the four faces at 48 pt in a 148 pt diamond at right 12, DS order: X north,
    A east, B south, Y west.
  - Landscape has L/R 120×40 on top, the 132 pt d-pad and the face diamond (148 pt, 48 pt
    faces) at the sides, Pause + Select bottom left and Start bottom right, all inside the
    symmetric inset and at most 148 pt in from it, so the screens get the middle.
  - Controllers map as for Mulberry (north → X, west → Y, shoulders → L/R).
  - No fast-forward (two DS frames per tick don't fit a phone's frame budget) and no rewind
    (a state is about 5.5 MB). The portrait top bar keeps the title centred with an empty slot
    where FF or Rewind would be.
- **Lid:** Pause has **Close lid / Open lid** where the other fruits have Fast forward or
  Rewind. Closing it is CORE-ABI v1.2 `set_lid`: games that support it go to sleep (the core
  draws black screens and keeps the audio pace); opening wakes them. It's only ever a player
  action, never automatic, and every session starts with the lid open.
- **Pause:** the portrait sheet is 600 pt tall for the Screens row. The Screens row shows in
  portrait too, labelled "Screens in landscape".
- **Battery save:** a DS cartridge doesn't say how big its save chip is, so the core reports
  no save until the game first uses the chip, or until a restored `.sav` sizes it. The app
  restores a `.sav` whenever one exists, without waiting for a size, and the Pause footer's
  "`.sav` written" appears once the chip is known. A save of a non-standard size (such as a
  DeSmuME `.dsv`, which carries an emulator footer) is refused, and the game boots without it.
- **Files:** `.nds`, loose or inside a zip. Saves sit beside the game as `.sav`. State slot
  thumbnails are 2:3, both screens as the frame stacks them.
- **Library:** No. 10, "DS". The Pear still-growing tile is gone from the Basket. The Basket
  card and the 16 px sprite come from Pear's branding (`docs/branding` in the pear repo).

## 14. Fig (PlayStation)

There is no phone mock for Fig; this section is the spec, and the Android app follows it too.
The core is CORE-ABI v1.3 (`fb_fig_*`, [CORE-ABI.md](CORE-ABI.md#v13-additions)). It reads a disc from its
files through FbFile read callbacks, so the app never loads a disc into memory.

- **Games are folders.** A PS1 game is `Fig/games/<Title>/`. The folder's name is the title.
  It holds one of:
  - a `.cue` and the files its `FILE` lines name (matched without case);
  - a single `.iso` or `.bin`;
  - **multi-disc:** subfolders named "Disc N" (any name with "disc" and a number, sorted by
    the number), each holding one disc as above;
  - an `.m3u` playlist in the folder, which wins over everything else. Its lines name the
    discs' cue or image files, relative to the folder.

  A folder with a missing file, or two images and no cue, isn't listed. A loose `.exe` (a PS-X
  EXE, homebrew) in `Fig/games/` is a game too. Loose `.cue`/`.bin`/`.iso` files at the top of
  `Fig/games/` aren't listed; the importer wraps them.
- **Import:**
  - Picked `.cue` files take the picked files their `FILE` lines name into a new folder named
    after the cue. A cue missing one of its files is skipped whole, and the result names it:
    "Quest.cue: missing Quest (Track 2).bin".
  - A lone `.iso` or `.bin` gets its own folder.
  - A picked folder is copied whole, if it holds a playable disc set.
  - A zip holding disc images is unpacked whole into a folder named after the zip. A zip over
    1.5 GB is refused with "unzip it in Files, then add the folder", since iOS unpacks
    entries in memory. A single
    top-level folder inside it, unless it's a "Disc N", is lifted up.
  - Inside a folder or zip, a missing file skips that one game. For a multi-disc game, one
    missing disc skips the whole game.
  - Files the app already owns (Documents, Inbox) are moved, not copied. A clashing folder name
    gets " 2", " 3"...
- **Keys:**
  - The game key (cover, play time) is **disc 1's `disc_id`**: SYSTEM.CNF's boot file, such as
    "SCUS_941.63". For an `.exe` it's the file's SHA-1.
  - State slots and `auto.state` are kept **per disc**, under the inserted disc's `disc_id`.
    A state holds no disc, so it only loads with its own disc in.
  - A disc without SYSTEM.CNF (`disc_id` "") is keyed "<Title>.disc<N>".
  - The current disc is remembered per game (by its relative path), and the game boots on it.
- **Memory cards:** card 1 is `Fig/games/<Title>.mcd`, beside the folder: the raw 128 KiB image
  other PS1 emulators use, shared by every disc of the game. It's restored at boot and written
  when the game changes it, and on Pause, Quit and backgrounding, like a battery save. Card 2
  isn't exposed; the name `<Title>.2.mcd` is reserved for it.
- **Swap disc…:** a Pause action for multi-disc games only. It lists the discs, the inserted
  one marked and disabled. Picking one calls `set_disc`: the core holds the lid open for 60
  frames and closes it on the new disc, so play carries on while it swaps. The states and slots
  switch to the new disc's, and a notice says "Disc 2 inserted". A disc the core refuses
  leaves the old one in, with a notice.
- **Picture:** `FB_DISPLAY_ASPECT_4_3` wins over the frame's size. Every frame (256–640 wide,
  interlaced up to 512 lines) fills the same rectangle: the base size (320×240, PAL 320×288)
  stretched to 4:3, at integer scale on the base height, nearest-neighbour. There's no Aspect
  row. On an iPhone 15 that's **3×** in portrait (960×720 px; 4× would be wider than the
  screen) and **4×** in landscape between the controls. Covers and state thumbnails are 4:3.
- **Controls** (DualShock; the face buttons by position, as CORE-ABI v1.3 maps them):
  - Portrait: L2 (112×40) over L1 (112×44) at left, R2 over R1 at right; the 156 pt d-pad at
    left 20; the four faces at 60 pt in a 184 pt diamond at right 16 (△ north = bit X, ○ east =
    A, ✕ south = B, □ west = Y); Select, **Analog** and Start (72×36 each) centred below.
  - Landscape: Pause + FF top left; L2 over L1 and R2 over R1 (120×40) below the top edge; the
    132 pt d-pad and the face diamond (148 pt, 48 pt faces) at the sides; Select bottom left,
    Analog + Start bottom right. Everything is inside the symmetric inset and at most 148 pt in
    from it.
  - **Analog** is the DualShock's mode button (bit 16), pressed while held. The key stays
    lit while `pad_analog` says the pad is in analog mode. The game can switch that itself, so
    the app polls it about five times a second.
  - Controllers: the sticks go to `set_axes` (Y positive down), not to the d-pad; the triggers
    are L2/R2; the stick clicks are L3/R3 (bits 14/15), never Select. Select matters on PS1
    (Metal Gear Solid's codec is Select):
    - a pad with a Home button: Options (Share / View / −) is **Select**, Menu (≡) is
      **Start**, and Home is Pause (the app asks iOS not to take Home as a system gesture);
    - a pad without Home: Options is Start and Menu is Pause, as for the other fruits, and
      Select is the on-screen key (a tap brings the touch controls back).
    - Android, the same rule: a pad with Home (`InputDevice.hasKeys(KEYCODE_BUTTON_MODE)`) has
      `KEYCODE_BUTTON_SELECT` as Select, `KEYCODE_BUTTON_START` as Start and
      `KEYCODE_BUTTON_MODE` as Pause; a pad without it keeps the other fruits' mapping
      (SELECT is Start, START is Pause).

    Rumble comes later.
- **Fast forward 2×**, best effort, in the portrait top bar, the landscape overlay and Pause.
  No rewind.
- **Pause:** the portrait sheet stays 520 pt, or 600 pt for a multi-disc game (Swap disc… adds a
  third row of actions). The footer says "`.mcd` written".
- **Library:** No. 4, "PS1". The Fig still-growing tile is gone from the Basket. The Basket
  card is fig's 256 px icon. The 16 px sprite is fig's 16 px favicon, for Paper and Night alike:
  fig's branding has no sprite or night favicon at 16 px yet.

## 15. Coconut (Atari 2600)

There is no phone mock for Coconut; this section is the spec, and the Android app follows it
too. The core is CORE-ABI v1.3 with only the 4:3 flag and `set_axes` (`fb_coconut_*`; coconut's
`docs/ffi-v1.3.md`). There's no new ABI.

- **Games:** `.a26` files in `Coconut/games/`. A `.bin` is not Coconut's: a lone `.bin` is a PS1
  disc image (§14). A zip holding an `.a26` imports it, as for the other cartridge fruits.
- **Picture:** the fixed 160×206 window a television shows (PAL 160×250), with
  `FB_DISPLAY_ASPECT_4_3`. Every frame fills the same 4:3 rectangle of the base height, at
  integer scale, nearest-neighbour. There's no Aspect row: the 4:3 flag wins over `tv_par`
  (103/60). On an iPhone 15 that's **4×** in portrait (1099×824 px). Covers and state thumbnails
  are 4:3.
- **Controls** (the CX40 joystick has one button):
  - Portrait: the 156 pt d-pad at left 20; one round **Fire** button (96 pt, bit A) level with
    it at right 20; **Select** and **Reset** (72×36, bits Select and Start: GAME SELECT and GAME
    RESET, pressed while held) centred below. Offsets as Olive's.
  - Landscape: the 150 pt d-pad and Fire (88 pt) at the sides; Pause + Select bottom left,
    Reset + FF bottom right, inside the symmetric inset.
  - **Paddles:** a game that polls the paddle ports switches the core to paddle mode by itself.
    The d-pad's Left/Right then turn the knob and Fire is the paddle's button. Nothing else
    changes on screen.
  - Controllers: the usual mapping (§4.6). The d-pad and left stick are the joystick, east and
    south fire, Options is Reset (Start), L3 is Select, Menu is Pause. The left stick also goes
    to `set_axes` (left X), so in paddle mode a stick sets the knob outright.
- **Console switches** (the difficulties and TV TYPE) are in **Pause only**: a "Console" row
  of three toggle buttons, each naming its switch's position: "Left B"/"Left A", "Right
  B"/"Right A", "Colour"/"B&W". The lit state means A, or B&W.
  - Play input never carries L, R or X for Coconut (touch or controller), so a shoulder press
    can't flip a switch by accident. A Pause button presses its bit once on port 0, on top of
    the held buttons, and lets it go; the core flips on the press.
  - The app mirrors the positions. A session starts at the core's defaults (both B, Colour);
    reset and state loads keep them (host inputs).
- **Fast forward 2×**, in the portrait top bar, the landscape overlay and Pause. No rewind.
- **No saves:** `sram_size` is 0, so there's no save file; the Pause footer says "no battery
  save". States are about 51 KB.
- **Pause:** the portrait sheet is 600 pt, for the Console row.
- **Library:** No. 22, "2600". The Basket card is coconut's 256 px icon. The 16 px sprite is
  coconut's 16 px favicon, for Paper and Night alike, as for Fig.
- **Test ROM:** coconut's own `hello.a26`, vendored as `coconut-hello.a26` so its title doesn't
  clash with `hello.gba`.

## 16. Kiwi (PC Engine / TurboGrafx-16)

There is no phone mock for Kiwi; this section is the spec, and the Android app follows it too.
The core is mapped against CORE-ABI v1.3 but uses only v1.0 and v1.1 calls, plus two Kiwi
extras, `fb_kiwi_set_region` and `fb_kiwi_set_six_button` (kiwi's `docs/ffi-v1.3.md`).

- **Games:** `.pce` HuCard images in `Kiwi/games/` (a copier header and bit-reversed
  TurboGrafx dumps are handled by the core). A zip holding a `.pce` imports it.
- **Region, from the file name** (a card's bytes don't say where it was sold, and US cards lock
  out on a PC Engine). It's a PC Engine (Japan) when one of the name's parenthesised groups
  lists "Japan" or "J", and no group lists USA, U, World or W: "(Japan)", "(J)". Anything else
  is a TurboGrafx-16 (US): "(USA)", "(Japan, USA)", no tag. Case-insensitive, items split on
  commas. It's set right after create, before the save restore and the first frame.
- **6-button pad:** a per-game toggle, "6-button pad", in the Game sheet's Settings… (a
  "Controller" section). Off by default: games not made for the Avenue Pad 6 can misread it.
  It's applied when the game starts.
- **Picture:** Mulberry's path (§12). Every dot clock (256, 341 or 512 wide) and line count is
  drawn into the rectangle of the base 256×240, at integer scale on the base. Pause's **Aspect**
  row applies (`tv_par` 8/7, no 4:3 flag), titled **Square** and **TV** for Kiwi (Square is
  16:15 at 256×240, TV about 1.22:1; "8:7" and "4:3" are SNES numbers). Kiwi keeps its own
  choice (default Square) and has no Settings row. Covers and thumbnails are 256:240.
- **Controls:**
  - Portrait, 2-button pad: the 156 pt d-pad at left 20; **II** (bit B) and **I** (bit A), 76 pt,
    side by side at right 20 (I on the right, a little higher); **Select** and **Run** (bit
    Start) centred below. Offsets as Olive's.
  - Portrait, 6-button pad: the Avenue Pad's two rows of three, 56 pt with 6 pt gaps, at right
    20: **III II I** on the bottom row and **IV V VI** above it (III = X, IV = Y, V = L, VI =
    R).
  - Landscape: the 150 pt d-pad, and II and I (68 pt) or the two rows (52 pt) at the sides;
    Pause + Select bottom left, Run + FF bottom right, inside the symmetric inset.
  - Controllers: the usual mapping (§4.6). East is I, south is II; with the 6-button pad,
    north is III, west IV, and the shoulders V and VI.
- **Fast forward 2×**, in the portrait top bar, the landscape overlay and Pause. No rewind.
- **Saves:** the 2 KB backup RAM, always present, as `<Title>.sav`. A state load or reset keeps
  the live backup RAM.
- **Pause:** the portrait sheet is 600 pt, for the Aspect row.
- **Library:** No. 18, "PCE" ("PCE · TG16" in the Basket). The Basket card is kiwi's 256 px
  icon; the 16 px sprite is kiwi's, with its night variant.
- **Test ROM:** kiwi's own `hello.pce`, vendored as `kiwi-hello.pce`.

## 17. Cherry (Master System / Game Gear)

There is no phone mock for Cherry; this section is the spec, and the Android app follows it too.
The core is mapped against CORE-ABI v1.3 but uses only v1.0 and v1.1 calls, plus one Cherry
extra, `fb_cherry_create_named` (cherry's `docs/ffi-v1.3.md`).

- **Games:** `.sms` and `.gg` files in `Cherry/games/`. The system label is per game, like
  Olive's: "GG" for a `.gg` file, "SMS" otherwise. Consoles "SMS · GG".
- **Create:** always `fb_cherry_create_named` with the file name. Its extension picks the system
  (".gg" a Game Gear), and its tags the region (a Japan-only name is a Japanese Master System,
  with the FM unit). The app then reads the system from the core: 160×144 and one port is a
  Game Gear. That, not the extension, decides the overlay and the picture.
- **Picture:** a Master System frame is the 256×224 TV picture: the 192 VDP lines between two
  16-line bands of the border colour (a 224-line game fills it). Pause's **Aspect** row applies
  (`tv_par` 8/7) with Mulberry's titles, 8:7 and 4:3 · TV, and Cherry keeps its own choice
  (default 8:7, no Settings row). A Game Gear is 160×144 with square pixels and no Aspect row.
  Thumbnails and covers use the game's own base: 8:7, or 10:9 for a Game Gear.
- **Controls** (by position; there's no Select):
  - Portrait: the 156 pt d-pad at left 20; **1** (bit B) and **2** (bit A), 76 pt, side by side
    at right 20 (2 on the right, a little higher); one key, 72×36, centred below on bit Start:
    **Pause** on a Master System (the console's button, an NMI on the press) or **Start** on a
    Game Gear.
  - Landscape: the 150 pt d-pad, and 1 and 2 (68 pt) at the sides; the app's Pause bottom left;
    the console key and FF bottom right.
  - Controllers: the usual mapping (§4.6). East is 2, south is 1, Options is the console key.
- **Saves.** Cart RAM is always 32 KB, and a cart can't say whether it has a battery: the game
  decides by writing it.
  - `<Title>.sav` is written only once `sram_dirty` has turned true, or when a `.sav` already
    existed (it's restored at boot, 32768 bytes). Until then Pause says "no battery save".
  - **States carry cart RAM, and loading one rolls the save back** to what it was then. Every
    slot load and every resume from `auto.state` arms a one-generation backup: the first battery
    write after it first copies the current `.sav` to `<Title>.sav.bak`. Remove (with saves)
    deletes it too.
  - Pause says so under the state slots: "Loading a state also restores the game's save from
    that moment."
- **Fast forward 2×**, in the portrait top bar, the landscape overlay and Pause. No rewind.
- **Pause:** the portrait sheet is 600 pt on a Master System (the Aspect row).
- **Library:** No. 17. The Basket card is cherry's 256 px icon; the 16 px sprite is cherry's,
  with its night variant.
- **Test ROM:** cherry's own `hello.sms`, vendored as `cherry-hello.sms`.

## 18. Durian (Neo Geo)

There is no phone mock for Durian; this section is the spec, and the Android app follows it too.
The core is CORE-ABI v1.4 ([CORE-ABI.md](CORE-ABI.md#v14-additions); durian's
`docs/ffi-v1.4.md`): zip sets read through FbFile callbacks, the machine, the calendar and the
cabinet.

- **Games:** MAME-style zip sets and loose `.neo` files in `Durian/games/`. A zip is a Neo Geo
  set when a member is a P-ROM chip (`*.p1`, `*.sp2`, `*.ep1`, `*-p1.*`); the importer copies it
  **whole** (never unpacked) and lists it. `neogeo.zip` is skipped with "neogeo.zip: not needed,
  Durian has its own BIOS", and never listed. Parents are games too, so they're never hidden.
  The title is the file name, as for every fruit (no core is made to read the set's title: a
  create reads the whole cart, up to 96 MB).
- **Clones and parents.** The Library reads each zip's set name (`fb_durian_set_name`) and the
  parent a clone needs (`fb_durian_parent_set`) from its central directory only. A clone whose
  parent set no zip in `Durian/games` holds shows a "Needs · `<parent>`.zip in Durian/games"
  fact in the Game sheet, and Play says "`<Title>` needs `<parent>`.zip in Durian/games."
  instead of booting. Parents are found by their set name, so a renamed parent still counts.
- **Boot:** `create_files` with `files[0]` the game, then the zip holding its parent set (if it
  needs one), then every other Neo Geo zip as a fallback (an unused candidate costs only its
  central directory).
- **Keys:** the save is `Durian/games/<game_id>.sav` (`mslug.sav`, byte for byte the desktop's
  `<set>.sav`; 67584 bytes, the memory card then the MVS backup RAM), restored right after
  create. States are kept under `States/Durian/<game_id>`. The game_id is remembered per game
  after its first boot. A state never rolls the memory card back.
- **Machine** (Game sheet › Settings… › Machine, per game): System **MVS (arcade)** or **AES
  (home)**, Region **Japan / USA / Europe**, and **Free play**. Defaults MVS, USA, no free play
  (2026-10-12). They're power-on settings, applied at create, so a change applies the
  next time the game starts. Coins and demo sound stay at the backup RAM's defaults (no UI).
  The Game sheet's facts show "Machine · MVS (arcade) · USA".
- **Calendar:** the MVS calendar follows the device's local time, after create and after every
  state load (as GBA and Game Boy clock carts).
- **Picture:** 304×224, `FB_DISPLAY_ASPECT_4_3`: every frame fills the 4:3 rectangle, no Aspect
  row (the flag wins over `tv_par` 56/57). Covers and thumbnails are 4:3.
- **Controls** (the Neo Geo pad's arc by position: A at the bottom, B right, C left, D top):
  - Portrait: Mulberry's d-pad (156 at left 20) and face diamond (184, 60 pt faces at right 16):
    **D** north (bit X), **B** east (bit A), **A** south (bit B), **C** west (bit Y). Below them,
    **Coin** (bit L) on an MVS, or **Select** (bit Select) on an AES, then **Start**.
  - Landscape: Pause + FF top left, the d-pad (140) and the diamond (148, 48 pt) at the sides,
    Coin or Select bottom left, Start bottom right.
  - Free play doesn't hide Coin. SERVICE (bit 14, L3) is controller only.
  - Controllers: the usual mapping (§4.6), L is Coin.
- **Fast forward 2×**, in the portrait top bar, the landscape overlay and Pause. No rewind.
- **Library:** No. 21, "Neo Geo". The Basket card is durian's 256 px icon; the 16 px sprite is
  durian's, with its night variant.
- **Test sets:** durian's own `durian-hello.neo`, `durian-hello.zip` (set `durianhello`) and
  `durian-helloc.zip` (clone `durianhelloc`). The seeded Library has `durian-hello.zip`.

## 19. Plum (Genesis / Mega Drive)

There is no phone mock for Plum; this section is the spec, and the Android app follows it too.
The core is CORE-ABI v1.3 with only the v1.0 and v1.1 calls and the 4:3 flag (plum's
`docs/ffi-v1.3.md`); it has no extras.

- **Games:** `.md`, `.gen` and `.smd` cart images in `Plum/games/` (the core de-interleaves an
  `.smd`). **Not `.bin`:** a lone `.bin` stays a PS1 disc image (§14). A zip holding one of the
  three imports it. The region is the one the header prefers (Americas, then Europe, then
  Japan), chosen by the core; there's no Region setting.
- **6-button pad, from the header:** the core plugs a 6-button pad into both ports when the
  cart's device support field (`$190`-`$19F`) has a "6", else a 3-button pad. The app reads
  the same field (an `.smd` through its de-interleaved first block, as plum does) and shows the
  6-button controls only then. No toggle.
- **Picture:** 256 or 320 wide, 224 lines (240 PAL), doubled in interlace;
  `FB_DISPLAY_ASPECT_4_3`: every frame fills the base size's 4:3 rectangle, no Aspect row.
  Covers and thumbnails are 4:3.
- **Controls** (the Genesis pad by position: C east, B south, A west):
  - Portrait, 3-button pad: the 156 pt d-pad at left 20; **A B C** in a row, 56 pt with 6 pt
    gaps, at right 20, level with the d-pad's middle (A = bit Y, B = bit B, C = bit A);
    **Start** centred below. Offsets as Olive's.
  - Portrait, 6-button pad: the row drops to the d-pad's bottom and **X Y Z** sit above it (X =
    bit L, Y = bit X, Z = bit R); **Mode** (bit Select) and **Start** centred below.
  - Landscape: the 150 pt d-pad, and the row or two rows (52 pt) at the sides; Pause (+ Mode)
    bottom left, Start + FF bottom right, inside the symmetric inset.
  - Controllers: the usual mapping (§4.6): east C, south B, west A, north Y, L X, R Z, and
    Select is Mode.
- **Fast forward 2×**, in the portrait top bar, the landscape overlay and Pause. No rewind.
- **Saves:** the cart's backup memory (battery RAM or a serial EEPROM) as `<Title>.sav` when it
  has one (`sram_size` > 0). A state load keeps the live backup memory, so it never rolls a
  save back.
- **Library:** No. 11, "Genesis" ("Genesis · Mega Drive" in the Basket). The Basket card is
  plum's 256 px icon; the 16 px sprite is plum's, with its night variant.
- **Test ROM:** plum's own `plum-hello.md` (a 3-button cart), seeded in the Library.

## 20. Kumquat (PlayStation Portable)

There is no phone mock for Kumquat; this section is the spec, and the Android app follows it too.
The core is CORE-ABI v1.6 ([CORE-ABI.md](CORE-ABI.md#v16-additions); kumquat's
`docs/ffi-v1.6.md`): UMD images read through FbFile callbacks, a memory stick that is a folder,
the game's id and title, and a core-less probe. It's the first fruit on the frame queue (§7).

- **Games:** files in `Kumquat/games/`, each one game, never a folder:
  - UMD images: `.iso`, `.cso` (CISO) and `.chd`, booted with `create_disc` and read through
    FbFile callbacks (a 1.8 GB image is never loaded into memory);
  - homebrew and DRM-free downloads: `.pbp` (an `EBOOT.PBP`) and `.elf`, booted from memory
    with `create`. Not `.prx`: a PRX is a module, not a game.

  The title is the file name, as for every fruit.
- **Import.** Every picked `.iso`, `.cso`, `.chd`, `.pbp` and `.elf` goes through
  `fb_kumquat_probe` first:
  - **`.iso` is shared with Fig.** A lone `.iso` the probe accepts (a `PSP_GAME`) goes to
    `Kumquat/games`; anything else stays Fig's (§14: its own folder). A `.chd` the probe refuses
    is skipped with "`<name>`: not a PSP disc".
  - An `.elf`, `.pbp`, `.cso` or `.chd` the probe refuses is skipped with "`<name>`: not a
    PSP game".
  - A file named `EBOOT.PBP` (any case) is renamed to its title, `<TITLE>.pbp` (the probe's
    PARAM.SFO `TITLE`, with `/ \ : * ? " < > |` replaced by spaces), so two homebrew games
    don't both import as "EBOOT". With no title it stays "EBOOT", and " 2" and so on follow.
  - A zip holding one PSP image or PBP is unpacked into `Kumquat/games` (the 1.5 GB zip limit
    applies, §14). A zip holding a PS1 disc is Fig's, as before.
  - Files the app already owns are moved, not copied (as §14).
- **Encrypted games.** The probe reports an encrypted boot executable (`encrypted = true`); a
  retail image that was never decrypted can't run. It's **listed** anyway, so a file dropped in
  through Files doesn't silently vanish, with a fact in the Game sheet, "Status · Encrypted.
  Kumquat plays decrypted games only.", and Play says "`<Title>` is encrypted. Kumquat plays
  decrypted games only." instead of booting. The importer still copies it, and its result line
  says "`<name>`: encrypted, can't be played".
- **Keys:** the game key (covers, play time, states) is **the probe's `game_id`**: the PARAM.SFO's
  `DISC_ID` in lower case ("ulus10002"), or `psp-<hash>` for homebrew. Never the file's SHA-1:
  hashing a 1.8 GB image on every launch is too slow on a phone. The probe runs once per file
  and is remembered (by path, size and modification date). Two consequences, both intended:
  - an ISO and a CSO of the same game share one game_id, so they share states, cover and play
    time, and a state made with one loads with the other;
  - a state from another version or build of the game (an update, a re-built homebrew) is
    refused by the core's identity check (CORE-ABI v1.6 rule (b)), and the slot says "couldn't
    be loaded", as for any foreign state.
- **The memory stick:** `Documents/Kumquat/ms0`, made when the app starts, **one folder for
  every PSP game** (as on a PSP): saves are `ms0/PSP/SAVEDATA/<save>/` with their `PARAM.SFO`
  and `ICON0.PNG`. It's visible in the Files app, so saves move to and from a PSP or the desktop
  by copying folders. `set_memstick` gets its path right after create, before the first frame.
  - **No `.sav`:** `sram_size` is 0. The Pause footer says "saves on the memory stick".
  - **Backup.** The app watches `memstick_writes`. Once it has changed and then stayed the same
    for a second (the game finished saving), the app copies each save folder that changed since
    the last backup to `Documents/Kumquat/ms0-backup/PSP/SAVEDATA/`, on the emulation thread
    between two frames (CORE-ABI v1.6: the folder is quiet only between calls). So a crash
    during a save keeps the last complete one there, and a player can copy it back in Files.
    (Android: `filesDir/Kumquat/ms0`, not visible in a file manager, so it adds Export and
    Import of the stick as a zip in Settings › Storage; iOS has Files instead.)
  - Changes made in Files while a game runs reach the game at its next start (CORE-ABI v1.6,
    a live stick).
  - **Remove** (Game sheet) deletes the image and its states, **never the stick**: the saves
    on it belong to the PSP, not to one file (another image of the same game uses them).
- **States:** under `States/Kumquat/<game_id>`. A PSP state is about 36 MB raw; on disk it's
  zlib-compressed like every fruit's state (`FBZ1`, §6), a few MB. A state never holds the UMD
  or the stick, so it never rolls a save back.
- **Picture:** 480×272, square pixels (the PSP's screen is 16:9 at 1:1), fixed size; no Aspect
  row. Integer scale: on an iPhone 15 **2×** in portrait (960×544 px) and **3×** in landscape
  (1440×816 px) between the controls. Covers and state thumbnails are 30:17 (480:272).
- **Controls** (the PSP by position: △ north = bit X, ○ east = A, ✕ south = B, □ west = Y,
  so ✕ is the B = confirm convention; CORE-ABI v1.6):
  - Portrait: **L** and **R** shoulders (112×44) at the top corners, 440 pt above the safe-area
    bottom; the **d-pad** (140) at left 20 below L; the **nub** (a 104 pt round stick) under the
    d-pad, centred on it; the **face diamond** (168, 56 pt faces) at right 16, level with the
    d-pad; **Select** and **Start** (72×36) centred along the bottom.
  - Landscape: Pause + FF top left; L and R (120×40) below the top edge; the d-pad (120) under
    L, the nub (88) under the d-pad; the diamond (120, 40 pt faces) under R; Select + Start
    bottom right. Everything is at most **120 pt** in from the symmetric inset, so the 3×
    picture fits between the controls on an iPhone 15.
  - **The nub** is a virtual stick: a touch that starts on it stays bound to it (as the d-pad's)
    and its offset from the stick's centre, clamped to the circle, is the stick: LX/LY through
    `set_axes`, -32768..32767, Y positive down. The inner 10% of the radius is the dead zone
    (0, 0); lifting returns it to the centre. A knob drawn at the finger shows where it is.
  - Controllers: the left stick goes to `set_axes` (the nub), not to the d-pad; the d-pad is the
    d-pad; the faces by position; L/R and the triggers are L/R. Select and Start follow Fig's
    rule (§14): a pad with Home has Options = Select, Menu = Start and Home = Pause; a pad
    without Home has Options = Start, Menu = Pause and Select on screen.
- **Speed:** on the frame queue, at depth 2 by default (§7). **Fast forward 2×**, best effort, in
  the portrait top bar, the landscape overlay and Pause. **No rewind** (a 36 MB state can't be
  snapshotted every other frame).
- **Pause:** the portrait sheet is 520 pt (no extra rows).
- **Library:** No. 14, "PSP". The Basket card is kumquat's 256 px icon; the 16 px sprite is
  kumquat's, with its night variant.
- **Test ROM:** kumquat's own `hello.pbp` (MIT), vendored as `kumquat-hello.pbp`, seeded in the
  Library. Its golden (60 frames: `4ffb41d17f9702b5`) and `game_id` (`psp-06494e2a2f2d5d8a`)
  are in `golden.rs` and `CoreTests.swift`.

## 21. Starfruit (Nintendo 64)

There is no phone mock for Starfruit; this section is the spec, and the Android app follows it
too. The core is CORE-ABI v1.5 ([CORE-ABI.md](CORE-ABI.md#v15-additions); starfruit's
`docs/ffi-v1.5.md`): a cartridge in memory, an analog stick, the C buttons, the cartridge's save
chip, the Controller Pak or Rumble Pak, the Expansion Pak and a `game_id`. It runs on the frame
queue (§7), as Kumquat does.

- **Games:** files in `Starfruit/games/`: `.z64`, `.n64` and `.v64`, any byte order (the core
  reads it from the first word). A zip holding one is unpacked into `Starfruit/games` (the 1.5 GB
  zip limit applies, §14). The title is the file name, as for every fruit.
- **Keys:** the game key (covers, play time, states, saves) is the `game_id`, CORE-ABI v1.5
  rule (c): `<game code>-<CRC1>` ("nsme-635a2bff"), else `n64-<CRC1><CRC2>`, else (both CRCs
  zero) `n64-<FNV-1a 64 of the big-endian image>`. The app computes it from the header itself,
  byte-swapping a `.v64` or `.n64` first, so the Library never makes a core (a create reads the
  whole cartridge, up to 64 MB); it's remembered per file (path, size, modification date).
  Unit tests check the app's id against `fb_starfruit_game_id` for every byte order. So a `.z64`
  and a `.v64` of the same game share states, saves, cover and play time.
- **Saves**, beside the games and named as CORE-ABI v1.5 rule (c) says:
  - The **cartridge save**: `Starfruit/games/<game_id>.sav`, the raw chip (512 or 2048 bytes of
    EEPROM, 32 KiB SRAM or 128 KiB FlashRAM), byte for byte the desktop's `.eep`/`.sra`/`.fla`.
    Restored with `sram_write` right after create, before the first frame. The chip size is
    whatever the game settles on; the app re-reads `sram_size` on every flush (it's 0 until the
    game first touches its save) and writes the file only once it's non-zero.
  - The **Controller Pak**: `Starfruit/games/<game_id>.mpk`, exactly 32 KiB, through `card_*`
    on slot 0 (port 0). It's restored with `card_write` after create whether or not a Controller
    Pak is plugged in, and flushed when `card_dirty` says so, the same way as the `.sav`.
  - The Pause footer says "`.sav` written" or "`.mpk` written", whichever was last.
  - A state never holds the save chip or the pak, so it never rolls a save back.
- **The pak** (Game sheet › Settings… › Controller pak, per game): **Controller Pak** (default),
  **Rumble Pak** or **None**, set with `set_pak(0, kind)` right after create. It applies the
  next time the game starts (a pak changed mid-game reads to the game as a swap; not offered).
  The Game sheet's facts show "Pak · Controller Pak".
- **Rumble** (Rumble Pak only): while `rumble(0)` reports the motor running, the connected
  controller's haptics run if it has them; otherwise the phone's (a continuous CoreHaptics event
  on iOS, the vibrator on Android), only while Settings › Play › "Haptics on touch controls" is
  on. `rumble(0)` is read on the emulation thread after each `run_frame` (the core is
  single-threaded) and carried with that frame through the queue, so the motor follows the frame
  being presented (with the queue off, the frame just run) and lines up with the picture. It
  stops at Pause and on quit. (Android's amendment, 2026-10-15.)
- **The Expansion Pak** is always in (the core's default, 8 MB); there's no setting. A state
  made at the other RDRAM size still loads (rule (b)).
- **Picture:** variable size (256-640 wide, 1-576 high; `hello.z64` is 320×237) with
  `FB_DISPLAY_ASPECT_4_3`: every frame fills 4:3, as Fig's (§14), so there's no Aspect row.
  Integer / Fill as for Fig. Covers and thumbnails are 4:3.
- **Controls** (the N64 pad; CORE-ABI v1.5 maps by position):
  - **A** = mask bit B (south), **B** = bit Y (west), **Z** = bit L2 (12), **L** = bit L,
    **R** = bit R, **Start** = bit Start, the **d-pad**, and the **C buttons** = bits 17-20
    (C-Up, C-Down, C-Left, C-Right). There's no Select.
  - **The stick** is Kumquat's nub (§20: a touch that starts on it stays bound to it, its offset
    clamped to the circle, the inner 10% a dead zone, the knob drawn at the finger) sending LX/LY
    through `set_axes`; the core scales them to ±80 counts. RX/RY stay 0 from the touch overlay.
  - Portrait (from the top, 440 pt above the safe-area bottom): **L** (88×44) top left and
    **R** (88×44) top right; **Z** (88×44) under L. On the left, the **d-pad** (120) at left 20,
    with the **stick** (128) under it, centred on it. On the right, the **C buttons** as a
    diamond (132, 44 pt keys marked ▲ ▼ ◀ ▶, drawn like every overlay key in shelf ink: no new colour) at right 16, level with the d-pad, and
    under it **B** (52, round) up and left of **A** (64, round), as on the pad. **Start**
    (72×36) centred along the bottom.
  - Landscape: Pause + FF top left; L (72×36) and Z (72×36) side by side below the top edge on
    the left, R (72×36) on the right; the d-pad (100) under L, the stick (108) under the d-pad;
    the C diamond (112, 36 pt keys) under R, B (44) and A (56) under it; Start (64×32) bottom
    right. Everything is at most **150 pt** in from the symmetric inset, so the 4:3 picture fits
    between the controls on an iPhone 15.
  - Controllers (§4.6): the left stick is the stick (`set_axes` LX/LY), the d-pad the d-pad;
    the **right stick presses the C buttons** (`set_axes` RX/RY: past half deflection, CORE-ABI
    v1.5); south = A, west = B, north = C-Left, east = C-Down (so a pad without a right stick
    still has two C buttons); L1 = L, R1 = R, **both triggers = Z**. Start follows Fig's rule
    (§14) minus Select: a pad with Home has Menu = Start and Home = Pause; a pad without Home has
    Options = Start and Menu = Pause.
- **Ports:** port 0 only, as every fruit. Ports 1-3 stay unplugged (the core's default).
- **Speed:** on the frame queue, at depth 2 by default (§7). **Fast forward 2×**, best effort,
  in the portrait top bar, the landscape overlay and Pause. **No rewind** (an 8 MB-plus state
  can't be snapshotted every other frame). Speed on a phone is the A18 bar starfruit's M8 met;
  GoldenEye runs slow in its heavy scenes (a documented exemption), with nothing in the UI
  about it.
- **Pause:** the portrait sheet is 520 pt (no extra rows).
- **Library:** No. 5, "N64". The Basket card is starfruit's 256 px icon (its night variant in
  Night); the 16 px sprite is starfruit's 16 px favicon, with a night one rasterised from
  `starfruit-mark-small-night.svg`.
- **Test ROM:** starfruit's own `hello.z64` (MIT, `tests/roms`), vendored as
  `starfruit-hello.z64`, seeded in the Library. Its golden (60 frames, default Expansion Pak:
  320×237, `d48b21527211f159`) and `game_id` (`n64-2db94bd5470db650`) are in `golden.rs` and
  `CoreTests.swift`.

## 22. Peach (Sega Saturn)

There is no phone mock for Peach; this section is the spec, and the Android app follows it too.
The core is CORE-ABI v1.8 (peach's `docs/ffi-v1.8.md`, frozen at `85eb760`; CORE-ABI.md gains
its summary when Peach is pinned). It covers discs read through FbFile callbacks, a six-button
pad and the analog device, the console's backup RAM (one for every game), the region, the clock,
the game's id and title, a core-less probe, and the status `FB_ERR_IO` ("couldn't read the
disc"). Every game is a disc: `create` refuses everything.

- **Games are folders**, as Fig's (§14): `Peach/games/<Title>/`, the folder's name being the
  title. It holds one of:
  - a `.cue` and the files its `FILE` lines name (matched without case);
  - a single `.chd`;
  - a single 2048-byte-sector `.iso`;
  - **multi-disc:** "Disc N" subfolders, or an `.m3u`, with Fig's rules.

  A folder with a missing file isn't listed. Loose images at the top of `Peach/games/` aren't
  listed; the importer wraps them.
- **Import: basket's disc probe** (`docs/DISC-PROBE.md` in 0x000NULL/fruit-basket, the rule
  for the launcher and both apps). From Peach's pin it replaces the shared-extension routing in
  §14 and §20 for every disc fruit.
  - **Every** installed disc fruit's signature probe runs on each picked `.cue`, `.chd`, `.iso`,
    `.bin` and disc zip (the extension never decides on its own). The probes are Peach's
    `fb_peach_probe`, Kumquat's `fb_kumquat_probe` and Fig's PS1 row. Fig has no core probe yet
    (its row is owed), so the app checks that row itself:
    - the PVD (sector 16, `CD001`) has the system identifier `PLAYSTATION`, and `SYSTEM.CNF`
      has a `BOOT` line and no `BOOT2`;
    - or there's no `SYSTEM.CNF` and `PSX.EXE` is in the root.

    The containers (raw and cooked sectors, a cue's first data track, CHD metadata and hunks
    under the caps, a zip's first image entry) are DISC-PROBE's. Unit tests run every file in
    basket's `testdata/disc-probe` against its `MANIFEST.tsv` line, as Android's do.
  - **Exactly one** match: the disc goes to that fruit. A Saturn disc goes to `Peach/games` in
    its own folder; the cue rules, the zip rules and the 1.5 GB zip limit are Fig's (§14). The
    order the probes run in never matters.
  - **A lone Saturn data track** (a `.bin` with no cue that Peach's probe accepts):
    - the app writes a one-track cue (`TRACK 01 MODE1/2352` or `MODE1/2048`, `INDEX 01
      00:00:00`) inside its own `Peach/games/<Title>/` copy, beside the copied `.bin`, and never
      beside the player's source file;
    - the mode comes from the sync pattern (the 12 bytes `00 FF×10 00` at the start of a raw
      sector), never from the file's size;
    - Peach's `create_disc` then takes the folder as any cue game.

    A lone `.iso` needs no cue: `create_disc` takes it as it is.
  - **A PS1 `.chd`** (Fig's row matches) is skipped with "`<name>`: a PS1 disc, but Fig plays
    only .cue, .bin and .iso". Fig's core reads no CHD.
  - **None:** refused, "`<name>`: not a recognised disc". There is no fallback to Fig: an
    unmatched `.cue` is refused too.
  - **More than one:** a probe bug. The player picks the console in one sheet at the end of the
    import, and the import result reports it.
  - **A read error** (`FB_ERR_IO`, or the app-side PS1 check failing a read): "`<name>`:
    couldn't read the disc", never "not recognised".
  - The import result lists the reasons, not only a count. Kumquat's `.cso`, which no other
    fruit claims, isn't probed (DISC-PROBE's one exception). Saturn discs that an earlier build
    imported into `Fig/games` are not moved.
- **Keys:**
  - The game key (cover, play time, settings) is **disc 1's `game_id`** from the probe, run once
    per disc and remembered (by path, size and modification date), as for Kumquat. In v1.8 the
    `game_id` is per disc (rule (a)), so a set is keyed by its first disc.
  - State slots and `auto.state` are kept **per disc**, under the inserted disc's `disc_id`
    (`mk-81307-1-v1000`). A state holds no disc, so it only loads with its own disc in.
  - The current disc is remembered per game, and the game boots on it (Fig's rule).
- **The backup RAM** is the console's, not the game's: one file for every Saturn game,
  **`Peach/internal.bup`**. It is exactly 32 KiB in Peach's own `PEACHBUP` layout, byte for
  byte the desktop's `internal.bup`, so it copies between the desktop and the apps (not to other
  Saturn emulators).
  - It's restored with `sram_write` right after create, before the first frame, for every game.
    A missing file restores nothing: the game sees a new console's empty store.
  - It's written when `sram_dirty` says so, and on Pause, Quit and backgrounding. Before each
    overwrite, the previous file is kept as `Peach/internal.bup.bak`.
  - A file of the wrong size (`FB_ERR_ARG`) isn't restored. It's renamed
    `internal.bup.bad`, and the game starts with an empty store and a notice: "internal.bup
    couldn't be read; kept as internal.bup.bad".
  - **Remove…** never deletes `internal.bup`: it holds every game's saves.
  - A state never holds the backup RAM, so it never rolls a save back. The Pause footer says
    "`internal.bup` written".
- **Swap disc…:** Fig's Pause action (§14), for multi-disc games only. It lists the game's
  discs from its folder; the app doesn't read maker IDs or set numbers itself. Picking one
  calls `set_disc`, and **the core decides** (rule (g): the same maker ID and CD-x/y set size).
  - On success, as Fig: the lid opens for 60 fields, the states switch to the new disc's, and a
    notice says "Disc 2 inserted".
  - `FB_ERR_ROM`: "Disc 2 isn't part of this game".
  - `FB_ERR_IO`: "Couldn't read disc 2".

  Either refusal leaves the old disc in.
- **Settings** (Game sheet › Settings…, per game; both are power-on settings, applied at create,
  so a change applies the next time the game starts):
  - **Region:** **Auto** (default: from the disc, U before J before T before E), **North
    America**, **Japan**, **Asia** or **Europe**, through `set_region` 0-4. Europe changes only
    what the game sees: the core runs every disc at NTSC timing (PAL isn't modelled in v1.8).
    The Game sheet's facts show "Region · Auto".
  - **Controller:** **Standard pad** (default, `FB_PAD_DIGITAL`) or **Analog** (the analog
    device, `FB_PAD_DUALSHOCK`), on port 0. The facts show "Controller · Analog".
- **The clock:** `set_rtc` with local time after create and after every `state_load`, as for
  Durian. There's no UI.
- **Picture:** variable size (320, 352, 640 or 704 wide; 224 or 240 high, doubled when
  interlaced) with `FB_DISPLAY_ASPECT_4_3`: every frame fills the base size's 4:3 rectangle
  (320×224), as Fig's (§14), so there's no Aspect row. On an iPhone 15 that's **3×** in
  portrait (896×672 px; 4× would be wider than the screen) and **4×** in landscape (1195×896
  px). Integer / Fill as for Fig. Covers and thumbnails are 4:3.
- **Controls** (the Saturn pad by position, Plum's six-face layout, §19, so the two Sega fruits
  agree):
  - **A B C** in a row = bits Y, B, A (west, south, east). **X Y Z** above them = bits L, X, R.
    The shoulder buttons **L** and **R** = bits L2 and R2 (12, 13). **Start**, the **d-pad**.
    There's no Select and no Mode.
  - Portrait: Plum's 6-button layout (the 156 pt d-pad at left 20; A B C at 56 pt with 6 pt
    gaps at right 20, at the d-pad's bottom; X Y Z above them). **L** (88×44) top left and
    **R** (88×44) top right, as Starfruit's; **Start** (72×36) centred below.
  - Landscape: Plum's landscape layout (the 150 pt d-pad, the two 52 pt rows at the sides),
    with L (72×36) on the left and R (72×36) on the right below the top edge; Pause bottom
    left, Start + FF bottom right, inside the symmetric inset.
  - **Analog** (the Controller setting): the touch overlay adds Kumquat's nub (§20) under the
    d-pad, as Starfruit's stick (§21), sending LX/LY through `set_axes`. On-screen **R** sets
    bit 13, which the core reads as Z fully down (R TRG and Z together). The overlay has no
    partial Z.
  - Controllers (§4.6): south = B, east = C, west = A, north = Y, **L1 = X, R1 = Z**, and the
    **triggers are L and R**.
    - The app derives bits 12 and 13 from the triggers' **analog values**, set at ≥ 0.9 of the
      travel (29491 of 32767, v1.8's threshold), never from the platform's "pressed" flag,
      which fires early. Both pad kinds use the same point, so L and R feel the same whichever
      is plugged in.
    - With **Analog**, the left stick is the device's X/Y (`set_axes` LX/LY), and the right
      trigger's travel is its Z: the app sends **six axes**, LX, LY, RX, RY, LT, RT, each
      trigger 0..32767. The core reads axis 5. A pad without analog triggers still reaches full
      Z through bit 13.
    - Start follows Starfruit's rule (§21): a pad with Home has Menu = Start and Home = Pause; a
      pad without Home has Options = Start and Menu = Pause.
- **Ports:** port 0 only, as every fruit; port 1 stays unplugged (the core's default). There's
  no multitap in v1.8.
- **Speed:** on the frame queue at depth 2 by default (§7), as Kumquat and Starfruit. The core's
  VDP2 worker asks for QoS user-interactive itself. **Fast forward 2×**, best effort, in the
  portrait top bar, the landscape overlay and Pause. **No rewind**: a state is a few MB, plus up
  to 4 MB with the Extended RAM cart, which is Fig's case too. Rows that miss full speed on a
  phone are documented "runs slow" (v1.8 rule (c)), with nothing in the UI about it.
- **Errors at Play:**
  - `FB_ERR_ROM`: "`<Title>` isn't a Saturn game Peach can run."
  - `FB_ERR_IO` (`CoreError.io`, new in v1.8): "Couldn't read `<Title>`'s disc."
  - A folder whose probe fails is still listed (a folder dropped in through Files doesn't
    silently vanish), and Play gives the message.
- **Pause:** the portrait sheet stays 520 pt, or 600 pt for a multi-disc game (Swap disc…), as
  Fig's.
- **Library:** No. 13, "Saturn". The Basket card is peach's 256 px icon (its night variant in
  Night); the 16 px sprite is peach's 16 px favicon, with a night one rasterised from
  `peach-mark-small-night.svg`.
- **Test disc:** peach's own spritetest (MIT), the release assets `peach-spritetest.cue` and
  `peach-spritetest.bin`, seeded in the Library as a folder. Its golden goes in `golden.rs` and
  `CoreTests.swift`: through `create_disc`, 60 fields, 320×224, FNV-1a 64 `92ee146e7650e925`,
  `game_id` `peach-test`, `disc_id` `peach-test-1-v1000`. The test keeps each FbFile's `ctx`
  alive for the core's lifetime (v1.3): Peach's own tests crashed on `reset` when they didn't.
