import XCTest

/// Walks the launcher (M4) and play (M3) flows and attaches a screenshot at each step, named so
/// the files sort and stay comparable across milestones. Run with the FruitBasketScreenshots
/// scheme, then `scripts/export-screenshots.sh <xcresult> <outdir>`.
///
/// Launch arguments: -fb-reset (clean Documents and defaults), -fb-seed-test-roms (the free test ROMs,
/// bundled in Debug builds only), -fb-ignore-controllers (the simulator's Mac
/// keyboard must not hide the touch overlay).
///
/// Every tap that starts a transition goes through `tap(_:expecting:)`. It waits for the control
/// to be hittable, taps, retries once if the next screen hasn't appeared within 2 s, then waits
/// up to 10 s. A tap during a sheet animation was the cause of an intermittent failure.
final class ScreenshotTour: XCTestCase {
    private var app: XCUIApplication!

    /// Cold launch, first frame, sheet animations.
    private let timeout: TimeInterval = 10

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(seed: Bool, extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-fb-reset", "-fb-ignore-controllers"] + (seed ? ["-fb-seed-test-roms"] : []) + extra
        app.launch()
    }

    /// The largest accessibility text size: Library, Game sheet and Pause must stay usable
    /// (text grows, nothing clips; the sheets scroll).
    func testLargeText() throws {
        launch(seed: true, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        libraryIsUp()
        settle(0.8)
        shot("12a-xxxl-library")

        tap("library.cover.hello", expecting: "game.continue")
        settle(0.5)
        shot("12b-xxxl-game-sheet")
        // Facts sit below the fold at this size; the sheet scrolls down to the Library link.
        let openLibrary = element("game.openLibrary")
        for _ in 0..<3 where !openLibrary.isHittable { app.swipeUp() }
        XCTAssertTrue(openLibrary.isHittable, "Game sheet scrolls to the Library link at XXXL")
        settle(0.3)
        shot("12b2-xxxl-game-sheet-scrolled")
        let play = element("game.continue")
        for _ in 0..<3 where !play.isHittable { app.swipeDown() }

        tap("game.continue", expecting: "play.pause")
        settle(1)
        tap("play.pause", expecting: "pause.resume")
        settle(0.7)
        shot("12c-xxxl-pause")
        // Quit sits below the fold at this size; it must still be reachable by scrolling.
        let quit = element("pause.quit")
        revealInPause(quit, "Pause scrolls to Quit at XXXL")
        shot("12d-xxxl-pause-scrolled")
    }

    /// Olive (Game Boy / Color): play, Pause with the palette row, a palette
    /// change, landscape, the Color game, and the fruit library with its GB / Color chips.
    func testOliveTour() throws {
        launch(seed: true)
        libraryIsUp()

        // Monochrome game: dmg-acid2. The Library is sorted Recent, then A-Z.
        tap("library.cover.dmg-acid2", expecting: "game.continue")
        settle(0.5)
        shot("20a-olive-game-sheet")
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: timeout), "touch controls are showing")
        settle(2)
        shot("20b-olive-portrait")

        tap("play.pause", expecting: "pause.palette.pocket")
        settle(0.7)
        shot("20c-olive-pause-palette")
        tap("pause.palette.pocket", expecting: "pause.resume", retry: false)
        settle(0.7)
        shot("20d-olive-pause-pocket")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("20e-olive-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.7)
        shot("20f-olive-pause-landscape")
        quitToLibrary()

        // Color game: cgb-acid2 keeps its own colours (no palette row).
        tap("library.cover.cgb-acid2", expecting: "game.continue")
        tap("game.continue", expecting: "play.pause")
        settle(2)
        shot("20g-olive-color-portrait")
        tap("play.pause", expecting: "pause.resume")
        settle(0.7)
        XCTAssertFalse(element("pause.palette.pocket").exists, "no palette row for a Color game")
        shot("20h-olive-color-pause")
        tap("pause.quit", expecting: "tab.library", retry: false)
        settle(1)

        // Fruit library: Basket › Olive, with the All / Game Boy / Color chips.
        tap("tab.basket", expecting: "basket.fruit.olive")
        tap("basket.fruit.olive", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("20i-olive-library")
    }

    /// Mulberry (SNES): play, Pause with Aspect and the cartridge line, the
    /// 4:3 TV aspect, landscape, the fruit library and the Settings aspect.
    func testMulberryTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.hdma-2100-glitch-2ch-0a", expecting: "game.continue")
        settle(0.5)
        shot("30a-mulberry-game-sheet")
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.x").waitForExistence(timeout: timeout), "X is on the overlay")
        XCTAssertTrue(element("overlay.y").exists, "Y is on the overlay")
        settle(2)
        shot("30b-mulberry-portrait")

        tap("play.pause", expecting: "pause.cartridge")
        settle(0.7)
        shot("30c-mulberry-pause")
        let tv = app.buttons["4:3 · TV"].firstMatch
        XCTAssertTrue(waitForHittable(tv), "Aspect › 4:3 · TV")
        tv.tap()
        settle(0.5)
        tap("pause.resume", expecting: "play.pause")
        settle(1.5)
        shot("30d-mulberry-portrait-tv")

        tap("play.pause", expecting: "pause.resume")
        let square = app.buttons["8:7"].firstMatch
        XCTAssertTrue(waitForHittable(square), "Aspect › 8:7")
        square.tap()
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("30e-mulberry-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.7)
        shot("30f-mulberry-pause-landscape")
        quitToLibrary()

        tap("tab.basket", expecting: "basket.fruit.mulberry")
        tap("basket.fruit.mulberry", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("30g-mulberry-library")
        tap("fruitLibrary.back", expecting: "tab.settings")

        tap("tab.settings", expecting: "settings.appearance")
        let aspect = app.buttons["4:3 · TV"].firstMatch
        for _ in 0..<3 where !aspect.isHittable { app.swipeUp() }
        settle(0.5)
        shot("30h-mulberry-settings-aspect")
    }

    /// Pear (DS): both screens stacked in portrait with the DS overlay, a stylus tap, Pause with
    /// the lid and Screens rows, the lid shut, landscape Top large and Side by side, and the
    /// fruit library.
    func testPearTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.pear-hello", expecting: "game.continue")
        settle(0.5)
        shot("40a-pear-game-sheet")
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.x").waitForExistence(timeout: timeout), "X is on the overlay")
        XCTAssertTrue(element("overlay.l").exists, "L is on the overlay")
        let touchScreen = element("play.touchScreen")
        XCTAssertTrue(waitForHittable(touchScreen), "the bottom screen takes the stylus")
        settle(2)
        shot("40b-pear-portrait")
        touchScreen.tap() // hello.nds doesn't draw touches; this checks the stylus path doesn't upset the game
        settle(0.5)

        tap("play.pause", expecting: "pause.screens")
        settle(0.7)
        shot("40c-pear-pause")
        let lid = element("pause.lid")
        XCTAssertTrue(waitForHittable(lid), "Pause › Close lid")
        settle(0.5) // the sheet settles before the tap (the lid step flaked in two full runs)
        lid.tap()
        waitForLabel(lid, "Open lid", "the lid is shut")
        tap("pause.resume", expecting: "play.pause")
        settle(1)
        shot("40d-pear-lid-shut")
        tap("play.pause", expecting: "pause.lid")
        let open = element("pause.lid")
        XCTAssertTrue(waitForHittable(open))
        settle(0.5)
        open.tap()
        waitForLabel(open, "Close lid", "the lid is open again")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("40e-pear-landscape-top-large")
        tap("overlay.pause", expecting: "pause.screens")
        let sideBySide = app.buttons["Side by side"].firstMatch
        revealInPause(sideBySide, "Screens › Side by side")
        sideBySide.tap()
        settle(0.5)
        shot("40f-pear-pause-landscape")
        tap("pause.resume", expecting: "overlay.pause")
        settle(1.5)
        shot("40g-pear-landscape-side-by-side")
        tap("overlay.pause", expecting: "pause.quit")
        quitToLibrary()

        tap("tab.basket", expecting: "basket.fruit.pear")
        // The fifth card can sit below the fold; tap reveals it.
        tap("basket.fruit.pear", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("40h-pear-library")
    }

    /// Fig (PS1): the seeded test disc (a game folder: a cue and two bins) in portrait with the
    /// PS1 overlay, the Analog key pressed, Pause, landscape, and the fruit library. Free test
    /// assets only, never a commercial disc.
    func testFigTour() throws {
        launch(seed: true)
        libraryIsUp()

        // The Library scrolled down to the Fig cover: covers pass behind a Paper strip under the
        // status bar, not under the clock.
        reveal(element("library.cover.fig-test-disc"))
        settle(0.5)
        shot("50-library-scrolled")
        tap("library.cover.fig-test-disc", expecting: "game.continue")
        settle(0.5)
        shot("50a-fig-game-sheet")
        // testFigTour runs first in the full tour, on a just-erased simulator. Its first Play tap
        // once landed while the sheet was still settling and did nothing (60394f0, 2026-10-08).
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1.5)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.l2").waitForExistence(timeout: timeout), "L2 is on the overlay")
        XCTAssertTrue(element("overlay.r2").exists, "R2 is on the overlay")
        let analog = element("overlay.analog")
        XCTAssertTrue(analog.exists, "Analog is on the overlay")
        settle(2)
        shot("50b-fig-portrait")
        analog.tap() // the DualShock goes analog; the key stays lit while it is
        settle(1)
        shot("50c-fig-analog-on")

        tap("play.pause", expecting: "pause.fastForward")
        settle(0.7)
        shot("50d-fig-pause")
        assertSlotsReadable(minWidth: 70)
        XCTAssertFalse(element("pause.swapDisc").exists, "one disc: no Swap disc")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("50e-fig-landscape")
        tap("overlay.pause", expecting: "pause.fastForward")
        settle(0.5)
        shot("50f-fig-pause-landscape")
        assertSlotsReadable(minWidth: 85)
        tap("pause.resume", expecting: "overlay.pause")
        settle(0.5)
        tap("overlay.pause", expecting: "pause.quit")
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.fig")
        // The sixth card sits below the fold; tap reveals it.
        tap("basket.fruit.fig", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("50g-fig-library") // light status bar on the dark shelf
        // The shelf stays open in the Basket tab while another tab shows: the status bar follows
        // the tab on screen (ShelfStatusBar), not the shelf's onAppear.
        tap("tab.settings", expecting: "settings.appearance")
        settle(0.5)
        shot("50h-settings-with-fig-shelf-open") // dark status bar on Paper
        tap("tab.basket", expecting: "fruitLibrary.back")
        settle(0.5)
        tap("fruitLibrary.back", expecting: "basket.fruit.fig")
        settle(0.5)
        shot("50i-fig-basket-after-shelf") // dark status bar again on Paper
    }

    /// Coconut (2600): Coconut's own hello.a26 in portrait with the one-button overlay, Pause
    /// with the Console row (a switch flipped), landscape, and the fruit library. Free test
    /// ROM only.
    func testCoconutTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.coconut-hello", expecting: "game.continue")
        settle(0.5)
        shot("60a-coconut-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: timeout), "Fire is on the overlay")
        XCTAssertFalse(element("overlay.b").exists, "one fire button")
        XCTAssertFalse(element("overlay.l").exists, "the switches are in Pause, not on the overlay")
        settle(2)
        shot("60b-coconut-portrait")

        tap("play.pause", expecting: "pause.console.leftDifficulty")
        settle(0.7)
        let left = element("pause.console.leftDifficulty")
        XCTAssertTrue(waitForHittable(left), "Pause › Console › Left B")
        left.tap()
        waitForLabel(left, "Left A", "the left difficulty is on A")
        settle(0.5)
        shot("60c-coconut-pause")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("60d-coconut-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("60e-coconut-pause-landscape")
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.coconut")
        // The seventh card sits below the fold; tap reveals it.
        tap("basket.fruit.coconut", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("60f-coconut-library")
    }

    /// Kiwi (PC Engine): Kiwi's own hello.pce in portrait with II and I, Pause with the Aspect
    /// row set to TV, landscape, and the fruit library. Free test ROM only.
    func testKiwiTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.kiwi-hello", expecting: "game.continue")
        settle(0.5)
        shot("70a-kiwi-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: timeout), "I is on the overlay")
        XCTAssertTrue(element("overlay.b").exists, "II is on the overlay")
        XCTAssertFalse(element("overlay.x").exists, "no III-VI without the 6-button pad")
        settle(2)
        shot("70b-kiwi-portrait")

        tap("play.pause", expecting: "pause.aspect")
        let tv = app.buttons["TV"].firstMatch
        XCTAssertTrue(waitForHittable(tv), "Aspect › TV")
        tv.tap()
        settle(0.7)
        shot("70c-kiwi-pause-tv")
        tap("pause.resume", expecting: "play.pause")
        settle(1.5)
        shot("70d-kiwi-portrait-tv")

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("70e-kiwi-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        let square = app.buttons["Square"].firstMatch
        revealInPause(square, "Aspect › Square")
        square.tap()
        settle(0.5)
        shot("70f-kiwi-pause-landscape")
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.kiwi")
        // The eighth card sits below the fold; tap reveals it.
        tap("basket.fruit.kiwi", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("70g-kiwi-library")
    }

    /// Cherry (Master System): Cherry's own hello.sms in portrait with 1, 2 and the console's
    /// Pause, Pause with the state note and the Aspect row, landscape, and the fruit library.
    /// Free test ROM only.
    func testCherryTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.cherry-hello", expecting: "game.continue")
        settle(0.5)
        shot("80a-cherry-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: timeout), "2 is on the overlay")
        XCTAssertTrue(element("overlay.b").exists, "1 is on the overlay")
        XCTAssertTrue(element("overlay.start").exists, "the console's Pause is on the overlay")
        XCTAssertFalse(element("overlay.select").exists, "no Select")
        settle(2)
        shot("80b-cherry-portrait")

        tap("play.pause", expecting: "pause.stateSaveNote")
        XCTAssertTrue(element("pause.aspect").exists, "a Master System has the Aspect row")
        settle(0.7)
        shot("80c-cherry-pause")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("80d-cherry-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("80e-cherry-pause-landscape")
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.cherry")
        // The ninth card sits below the fold; tap reveals it.
        tap("basket.fruit.cherry", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("80f-cherry-library")
    }

    /// Durian (Neo Geo): Durian's own test set durian-hello.zip (a zip set, kept whole) in
    /// portrait with the A-D arc and Coin, Pause, landscape, and the fruit library. Free test
    /// sets only, no BIOS.
    func testDurianTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.durian-hello", expecting: "game.continue")
        settle(0.5)
        shot("90a-durian-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.x").waitForExistence(timeout: timeout), "D is on the overlay")
        XCTAssertTrue(element("overlay.l").exists, "an MVS has Coin")
        settle(2)
        shot("90b-durian-portrait")

        tap("play.pause", expecting: "pause.fastForward")
        settle(0.7)
        shot("90c-durian-pause")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("90d-durian-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("90e-durian-pause-landscape")
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.durian")
        tap("basket.fruit.durian", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("90f-durian-library")
    }

    /// Plum (Genesis): Plum's own test ROM plum-hello.md (a 3-button cart) in portrait with A B C
    /// and Start, Pause, landscape, and the fruit library.
    func testPlumTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.plum-hello", expecting: "game.continue")
        settle(0.5)
        shot("95a-plum-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.y").waitForExistence(timeout: timeout), "A is on the overlay")
        XCTAssertTrue(element("overlay.a").exists, "C is on the overlay")
        XCTAssertTrue(element("overlay.start").exists, "Start is on the overlay")
        XCTAssertFalse(element("overlay.l").exists, "no X on a 3-button pad")
        XCTAssertFalse(element("overlay.select").exists, "no Mode on a 3-button pad")
        settle(2)
        shot("95b-plum-portrait")

        tap("play.pause", expecting: "pause.fastForward")
        XCTAssertFalse(element("pause.aspect").exists, "every Genesis frame fills 4:3")
        settle(0.7)
        shot("95c-plum-pause")
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("95d-plum-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("95e-plum-pause-landscape")
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.plum")
        tap("basket.fruit.plum", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("95f-plum-library")
    }

    /// Kumquat (PSP): Kumquat's own test program kumquat-hello.pbp on the frame queue, in
    /// portrait with the PSP's faces, L/R and the nub, Pause (no Aspect row, the stick footer),
    /// landscape, and the fruit library.
    func testKumquatTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.kumquat-hello", expecting: "game.continue")
        settle(0.5)
        shot("96a-kumquat-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.stick").waitForExistence(timeout: timeout), "the nub is on the overlay")
        XCTAssertTrue(element("overlay.x").exists, "Triangle is on the overlay")
        XCTAssertTrue(element("overlay.l").exists, "L is on the overlay")
        XCTAssertTrue(element("overlay.select").exists, "Select is on the overlay")
        settle(2)
        shot("96b-kumquat-portrait")

        tap("play.pause", expecting: "pause.fastForward")
        XCTAssertFalse(element("pause.aspect").exists, "square pixels: no Aspect row")
        settle(0.7)
        shot("96c-kumquat-pause")
        assertSlotsReadable(minWidth: 70)
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("96d-kumquat-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("96e-kumquat-pause-landscape")
        assertSlotsReadable(minWidth: 85)
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.kumquat")
        tap("basket.fruit.kumquat", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("96f-kumquat-library")
    }

    /// Starfruit (N64, UI-SPEC §21): the Game sheet with its Pak fact, the overlay (stick, C
    /// buttons, Z) in portrait and landscape, Pause both ways round, and the fruit library.
    func testStarfruitTour() throws {
        launch(seed: true)
        libraryIsUp()

        tap("library.cover.starfruit-hello", expecting: "game.continue")
        settle(0.5)
        shot("98a-starfruit-game-sheet")
        XCTAssertTrue(waitForHittable(element("game.continue")))
        settle(1)
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.stick").waitForExistence(timeout: timeout), "the stick is on the overlay")
        XCTAssertTrue(element("overlay.cup").exists, "C-Up is on the overlay")
        XCTAssertTrue(element("overlay.l2").exists, "Z is on the overlay")
        XCTAssertFalse(element("overlay.select").exists, "the N64 has no Select")
        settle(2)
        shot("98b-starfruit-portrait")

        tap("play.pause", expecting: "pause.fastForward")
        XCTAssertFalse(element("pause.aspect").exists, "every frame fills 4:3: no Aspect row")
        settle(0.7)
        shot("98c-starfruit-pause")
        assertSlotsReadable(minWidth: 70)
        tap("pause.resume", expecting: "play.pause")
        settle(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("98d-starfruit-landscape")
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("98e-starfruit-pause-landscape")
        assertSlotsReadable(minWidth: 85)
        quitToLibrary()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        tap("tab.basket", expecting: "basket.fruit.starfruit")
        tap("basket.fruit.starfruit", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("98f-starfruit-library")
    }

    /// The status-bar backing: the Library and the Basket scrolled so covers and cards would run
    /// under the clock, in Paper and in Night. A strip of the ground colour sits behind the status
    /// bar instead.
    func testStatusBarBacking() throws {
        launch(seed: true)
        libraryIsUp()
        for (mode, tag) in [("Paper", "paper"), ("Night", "night")] {
            setAppearance(mode)
            reveal(element("library.cover.kumquat-hello"))
            settle(0.5)
            shot("97a-library-scrolled-\(tag)")
            tap("tab.basket", expecting: "basket.fruit.kumquat")
            reveal(element("basket.fruit.kumquat"))
            settle(0.5)
            shot("97b-basket-scrolled-\(tag)")
            tap("tab.library", expecting: "library.sortLink")
        }
        setAppearance("System")
    }

    /// First run: no games yet.
    func testFirstRun() throws {
        launch(seed: false)
        XCTAssertTrue(waitForHittable(element("firstRun.add")))
        shot("00-first-run")
        tap("firstRun.fruit.crabapple", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("00b-crabapple-library-empty")
    }

    func testTour() throws {
        launch(seed: true)

        // M4: Library (Paper, then Night through Settings › Appearance)
        libraryIsUp()
        setAppearance("Paper")
        shot("01a-library-paper")
        setAppearance("Night")
        shot("01b-library-night")
        setAppearance("Paper")

        // Sort and view
        tap("library.sortLink", expecting: "sort.show")
        settle(0.5)
        shot("01c-sort-sheet")
        tap("sort.show", expecting: "library.sortLink")
        settle(0.5)

        // Game sheet
        tap("library.cover.hello", expecting: "game.continue")
        settle(0.5)
        shot("01d-game-sheet")

        // M3: Strawberry playing, portrait
        tap("game.continue", expecting: "play.pause")
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: timeout), "touch controls are showing")
        settle(2)
        shot("02-strawberry-portrait")

        // Pause open
        tap("play.pause", expecting: "pause.resume")
        settle(0.7)
        shot("03-pause-portrait")
        assertSlotsReadable(minWidth: 70)

        // Save state, then the Saved toast. No retry: a second tap would save twice.
        tap("pause.save", expecting: "toast.saved", retry: false)
        shot("04-saved-toast")

        // Load: Pause › Load state… › slot 1
        settle(0.5)
        tap("play.pause", expecting: "pause.load")
        tap("pause.load", expecting: "pause.slot.1", retry: false) // a second tap would leave pick mode
        settle(0.3)
        shot("05a-pause-pick-state")
        XCTAssertTrue(waitForHittable(element("pause.slot.1")))
        element("pause.slot.1").tap()
        XCTAssertTrue(waitForDisappearance(element("pause.resume")), "Pause closes after loading")
        settle(1)
        shot("05b-state-loaded")

        // Strawberry landscape, both ways round (the cutout on each side)
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("06a-strawberry-landscape-left")
        XCUIDevice.shared.orientation = .landscapeRight
        settle(1.5)
        shot("06b-strawberry-landscape-right")

        // Back to the library through the landscape Pause panel.
        tap("overlay.pause", expecting: "pause.quit")
        settle(0.5)
        shot("06c-strawberry-pause-landscape")
        quitToLibrary()
        shot("06d-library-with-continue")

        // Game sheet › Saves: the same tiles as Pause, two across, slot 1 holding the state
        // saved above. Loading it from here plays the game.
        tap("library.cover.hello", expecting: "game.saves")
        settle(0.5)
        tap("game.saves", expecting: "saves.slot.1")
        settle(0.7)
        shot("06e-saves-sheet")
        assertSlotsReadable(minWidth: 85, prefix: "saves.slot")
        element("saves.slot.1").tap()
        tap("play.pause", expecting: "pause.quit")
        quitToLibrary()

        // Crabapple playing
        tap("library.cover.AccuracyCoin", expecting: "game.continue")
        tap("game.continue", expecting: "play.rewind")
        settle(3) // also fills the rewind ring
        shot("07-crabapple-portrait")

        // Rewind held. The hold blocks the test, so the shot is taken right after release:
        // the rewound picture plus the "rewind · last N seconds kept" notice.
        XCTAssertTrue(waitForHittable(element("play.rewind")))
        element("play.rewind").press(forDuration: 1.5)
        shot("08-crabapple-rewind")

        // Pause in landscape
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("09a-crabapple-landscape")
        tap("overlay.pause", expecting: "pause.resume")
        settle(0.7)
        shot("09b-pause-landscape")
        assertSlotsReadable(minWidth: 85)
        quitToLibrary()

        // M4: Basket, a fruit library, Settings
        tap("tab.basket", expecting: "basket.fruit.strawberry")
        settle(0.5)
        shot("10a-basket")
        tap("basket.fruit.strawberry", expecting: "fruitLibrary.back")
        settle(0.5)
        shot("10b-strawberry-library")
        tap("fruitLibrary.back", expecting: "basket.fruit.strawberry")

        tap("tab.settings", expecting: "settings.appearance")
        settle(0.5)
        shot("11-settings")

        // Licences sits at the foot of About, below the fold; chd is in Libraries, below the app
        // and its 13 cores, and the List doesn't create its row until it is scrolled near.
        reveal(element("settings.licences"))
        tap("settings.licences", expecting: "licences.list")
        settle(0.5)
        shot("11a-licences")
        reveal(element("licences.crate.chd"))
        tap("licences.crate.chd", expecting: "licences.notice")
        settle(0.5)
        shot("11b-licence-chd")
    }

    // MARK: Helpers

    /// Waits for `identifier` to be hittable, taps it, and waits for `next` to exist. If `next`
    /// hasn't appeared after 2 s and the control is still there and hittable, taps once more
    /// (unless `retry` is false, for taps that aren't idempotent).
    private func tap(_ identifier: String, expecting next: String, retry: Bool = true,
                     file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier)
        if identifier.hasPrefix("library.cover.") || identifier.hasPrefix("basket.fruit.") {
            reveal(target)
            // Let the reveal's scroll come to rest: with more seeded covers, a tap mid-deceleration
            // once opened no Game sheet (testOliveTour, 7/8 at 04003bf; it passed alone).
            settle(0.4)
        } else if identifier.hasPrefix("pause.") {
            // Pause scrolls (landscape always, portrait for some fruits): bring the control into
            // view first, whichever way it lies.
            scrollPause(to: target)
        }
        if !waitForHittable(target) {
            // Record the state at the moment of failure; the hierarchy XCTest attaches later is
            // taken after teardown has turned the device back to portrait.
            let matches = app.descendants(matching: .any).matching(identifier: identifier)
            let detail = "orientation \(XCUIDevice.shared.orientation.rawValue), window \(app.windows.firstMatch.frame), "
                + "matches \(matches.count), exists \(target.exists), frame \(target.exists ? "\(target.frame)" : "-"), "
                + "alerts \(app.alerts.count), sheets \(app.sheets.count)"
            let attachment = XCTAttachment(string: detail + "\n\n" + app.debugDescription)
            attachment.name = "not hittable: \(identifier)"
            attachment.lifetime = .keepAlways
            add(attachment)
            add(XCTAttachment(screenshot: app.screenshot()))
            XCTFail("\(identifier) never became hittable (\(detail))", file: file, line: line)
            return
        }
        target.tap()
        let result = element(next)
        if retry, !result.waitForExistence(timeout: 2), target.exists, target.isHittable {
            target.tap()
        }
        XCTAssertTrue(result.waitForExistence(timeout: timeout), "\(next) didn't appear after tapping \(identifier)",
                      file: file, line: line)
    }

    /// Quit from a (landscape) Pause back to the Library, then portrait.
    /// Expects the tab bar, not a cover: in landscape the Library's cover grid starts below the
    /// fold, and its lazy cells don't exist until scrolled into view. Never retried, since Quit
    /// dismisses Play.
    /// Every Pause that quits checks Quit can be reached (in landscape the panel scrolls once
    /// the state slots take their full size).
    private func quitToLibrary() {
        revealInPause(element("pause.quit"), "Pause reaches Quit")
        tap("pause.quit", expecting: "tab.library", retry: false)
        XCUIDevice.shared.orientation = .portrait
        // Wait for the rotation itself (it lags under load), not just a fixed second.
        _ = poll(timeout) {
            let frame = app.windows.firstMatch.frame
            return frame.height > frame.width
        }
        settle(0.5)
        libraryIsUp()
    }

    /// Settings › Appearance, then back to the Library tab.
    private func setAppearance(_ title: String) {
        tap("tab.settings", expecting: "settings.appearance")
        // Scoped to the Appearance control: Olive's palette list has a "Paper" button too, further
        // down the Form, and app.buttons["Paper"] can resolve to that one (not hittable there).
        let control = app.segmentedControls["settings.appearance"]
        var option = control.buttons[title]
        if !control.exists {
            option = app.buttons.matching(NSPredicate(format: "label == %@ AND NOT (identifier BEGINSWITH 'settings.palette.')", title)).firstMatch
        }
        XCTAssertTrue(waitForHittable(option), "Appearance › \(title)")
        option.tap()
        tap("tab.library", expecting: "library.sortLink")
        settle(0.8)
    }

    /// The Library tab is showing (its sort link sits above the cover grid, so it's always on
    /// screen at the top; covers may be below the fold now that five games are seeded).
    /// The grid keeps its scroll position, so after a tour revealed a cover further down (and
    /// played it) the sort link can be scrolled off the top: scroll back up before giving up.
    private func libraryIsUp(file: StaticString = #filePath, line: UInt = #line) {
        let sortLink = element("library.sortLink")
        if !waitForHittable(sortLink, timeout: 3) {
            for _ in 0..<6 where !sortLink.isHittable {
                app.swipeDown()
                _ = poll(0.5) { sortLink.exists && sortLink.isHittable }
            }
        }
        XCTAssertTrue(waitForHittable(sortLink), "Library is up", file: file, line: line)
    }

    /// Scrolls a Library cover or a Basket card into view with drags in the left margin (see
    /// `drag`). The cover grid is lazy, so a cover below the fold doesn't exist until scrolled
    /// to, and the grid keeps its scroll position across visits, so the target may be above.
    /// Not `swipeUp()`: a fling from the app's centre twice (2026-10-08) left a cover or card
    /// below the fold.
    /// Once the target exists, the direction comes from its frame against the visible band
    /// (below the status bar, above the tab bar), as `scrollPause(to:)` does for Pause: the
    /// Basket grows a card per fruit, and a fixed run of drags up then down left the thirteenth
    /// card below the fold under load (testKiwiTour at e1997e5, testStarfruitTour at eb1caa4).
    /// A target a lazy grid hasn't made yet is looked for further down first, then back up.
    private func reveal(_ target: XCUIElement) {
        if poll(1, { target.exists && target.isHittable }) { return }
        let window = app.windows.firstMatch.frame
        let tabs = element("tab.library")
        let bandBottom = tabs.exists ? tabs.frame.minY : window.maxY
        let bandTop = window.minY + 60
        var blind = 0
        for _ in 0..<20 {
            if target.exists {
                let frame = target.frame
                if frame.minY >= bandTop, frame.maxY <= bandBottom {
                    if poll(1, { target.isHittable }) { return }
                    drag(up: true) // inside the band but covered: nudge it up
                } else {
                    drag(up: frame.maxY > bandBottom)
                }
            } else {
                drag(up: blind < 8)
                blind += 1
            }
            settle(0.4)
        }
    }

    /// One scroll, from 70% of the window's height to 30% (or back), in the left margin
    /// (2% in, 8 pt on a phone): outside every cover and card. A press that starts on a cover is
    /// a long-press to SwiftUI, which opens the cover's context menu instead of scrolling, and
    /// every later drag then lands on the menu's backdrop (c9b7887, 2026-10-08). If a menu is
    /// open anyway, a tap in the margin closes it first.
    private func drag(up: Bool) {
        let window = app.windows.firstMatch
        let margin = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        if app.buttons["Remove…"].exists {
            margin.tap()
            _ = poll(1) { !self.app.buttons["Remove…"].exists }
        }
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.7 : 0.3))
        let to = window.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: up ? 0.3 : 0.7))
        from.press(forDuration: 0.01, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.1)
    }

    /// Waits (generously) for a toggle's label after a tap. A real bug still fails, with the
    /// label actually shown and the hierarchy at that moment attached.
    private func waitForLabel(_ target: XCUIElement, _ label: String, _ what: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: target)
        guard XCTWaiter().wait(for: [expectation], timeout: 20) != .completed else { return }
        let shown = target.exists ? "\"\(target.label)\"" : "(gone)"
        let attachment = XCTAttachment(string: "expected \"\(label)\", shown \(shown)\n\n" + app.debugDescription)
        attachment.name = "label: \(what)"
        attachment.lifetime = .keepAlways
        add(attachment)
        add(XCTAttachment(screenshot: app.screenshot()))
        XCTFail("\(what): expected label \"\(label)\", shown \(shown) after 20 s", file: file, line: line)
    }

    /// Scrolls Pause until `target` is hittable. Swipes go to the Pause scroll view itself: in
    /// landscape the panel is on the right, and app.swipeUp() lands on the game.
    private func revealInPause(_ target: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        scrollPause(to: target)
        XCTAssertTrue(waitForHittable(target), what, file: file, line: line)
    }

    /// Scrolls Pause either way until `target` lies inside the scroll view. It works from frames,
    /// not isHittable: asking an element scrolled off the top for its hittability fails the test
    /// ("Activation point invalid", testPearTour at 11a7454).
    private func scrollPause(to target: XCUIElement) {
        let scroll = element("pause.scroll")
        guard poll(timeout, { target.exists }), scroll.exists else { return }
        for _ in 0..<6 {
            let view = scroll.frame.intersection(app.windows.firstMatch.frame)
            let frame = target.frame
            if frame.minY < view.minY {
                scroll.swipeDown()
            } else if frame.maxY > view.maxY {
                scroll.swipeUp()
            } else {
                return
            }
            settle(0.3)
        }
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The Pause state slots share the panel's width. In the 0.9.0 tour they had collapsed to
    /// "E…" boxes (a LazyVGrid at its 10 pt column minimum) and only the shots showed it.
    /// Portrait has four across (~85 pt on a 402 pt phone), landscape two (~96 pt).
    private func assertSlotsReadable(minWidth: CGFloat, prefix: String = "pause.slot", file: StaticString = #filePath, line: UInt = #line) {
        for slot in 1...4 {
            let tile = element("\(prefix).\(slot)")
            XCTAssertTrue(tile.waitForExistence(timeout: timeout), "slot \(slot) is in Pause", file: file, line: line)
            XCTAssertGreaterThanOrEqual(tile.frame.width, minWidth, "slot \(slot) is \(tile.frame.width) pt wide", file: file, line: line)
        }
    }

    // XCTNSPredicateExpectation re-checks on a ~1 s timer, which cost about a second per wait
    // (~35 waits in testTour). These poll every 0.1 s and return at once if already true.

    private func waitForHittable(_ element: XCUIElement, timeout: TimeInterval? = nil) -> Bool {
        poll(timeout ?? self.timeout) { element.exists && element.isHittable }
    }

    private func waitForDisappearance(_ element: XCUIElement) -> Bool {
        poll(timeout) { !element.exists }
    }

    private func poll(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return condition()
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment: XCTAttachment
        if let upright = Self.upright(screenshot.image, for: XCUIDevice.shared.orientation) {
            attachment = XCTAttachment(image: upright)
        } else {
            attachment = XCTAttachment(screenshot: screenshot)
        }
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Landscape screenshots come back in the portrait buffer. Bake an upright copy so the
    /// exported PNGs read correctly. Returns nil when no rotation is needed.
    private static func upright(_ image: UIImage, for orientation: UIDeviceOrientation) -> UIImage? {
        guard orientation.isLandscape, let cg = image.cgImage, cg.width < cg.height else { return nil }
        let turned = UIImage(cgImage: cg, scale: image.scale, orientation: orientation == .landscapeLeft ? .left : .right)
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in
            turned.draw(at: .zero)
        }
    }

    /// Lets animations finish and a few frames render.
    private func settle(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
}
