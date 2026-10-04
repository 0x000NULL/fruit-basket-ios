import XCTest

/// Walks the launcher (M4) and play (M3) flows and attaches a screenshot at each step, named so
/// the files sort and stay comparable across milestones. Run with the FruitBasketScreenshots
/// scheme, then `scripts/export-screenshots.sh <xcresult> <outdir>`.
///
/// Launch arguments: -fb-reset (clean Documents and defaults), -fb-seed-test-roms (hello.gba and
/// AccuracyCoin.nes, bundled in Debug builds only), -fb-ignore-controllers (the simulator's Mac
/// keyboard must not hide the touch overlay).
final class ScreenshotTour: XCTestCase {
    private var app: XCUIApplication!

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
    /// (text grows, nothing clips; the Pause sheet scrolls).
    func testLargeText() throws {
        launch(seed: true, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let hello = element("library.cover.hello")
        XCTAssertTrue(hello.waitForExistence(timeout: 10))
        settle(0.8)
        shot("12a-xxxl-library")
        hello.tap()
        XCTAssertTrue(element("game.continue").waitForExistence(timeout: 5))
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
        play.tap()
        XCTAssertTrue(element("play.pause").waitForExistence(timeout: 10))
        settle(1)
        element("play.pause").tap()
        XCTAssertTrue(element("pause.resume").waitForExistence(timeout: 5))
        settle(0.7)
        shot("12c-xxxl-pause")
        // Quit sits below the fold at this size; it must still be reachable by scrolling.
        let quit = element("pause.quit")
        if !quit.isHittable { app.swipeUp() }
        XCTAssertTrue(quit.isHittable, "Pause scrolls to Quit at XXXL")
        shot("12d-xxxl-pause-scrolled")
    }

    /// First run: no games yet.
    func testFirstRun() throws {
        launch(seed: false)
        XCTAssertTrue(element("firstRun.add").waitForExistence(timeout: 10))
        shot("00-first-run")
        element("firstRun.fruit.crabapple").tap()
        XCTAssertTrue(element("fruitLibrary.back").waitForExistence(timeout: 5))
        settle(0.5)
        shot("00b-crabapple-library-empty")
    }

    func testTour() throws {
        launch(seed: true)

        // M4: Library (Paper, then Night through Settings › Appearance)
        let hello = element("library.cover.hello")
        XCTAssertTrue(hello.waitForExistence(timeout: 10), "seeded hello.gba is listed")
        setAppearance("Paper")
        shot("01a-library-paper")
        setAppearance("Night")
        shot("01b-library-night")
        setAppearance("Paper")

        // Sort and view
        element("library.sortLink").tap()
        XCTAssertTrue(element("sort.show").waitForExistence(timeout: 5))
        settle(0.5)
        shot("01c-sort-sheet")
        element("sort.show").tap()
        settle(0.5)

        // Game sheet
        hello.tap()
        XCTAssertTrue(element("game.continue").waitForExistence(timeout: 5))
        settle(0.5)
        shot("01d-game-sheet")

        // M3: Strawberry playing, portrait
        element("game.continue").tap()
        XCTAssertTrue(element("play.pause").waitForExistence(timeout: 10))
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: 5), "touch controls are showing")
        settle(2)
        shot("02-strawberry-portrait")

        // Pause open
        element("play.pause").tap()
        XCTAssertTrue(element("pause.resume").waitForExistence(timeout: 5))
        settle(0.7)
        shot("03-pause-portrait")

        // Save state, then the Saved toast
        element("pause.save").tap()
        XCTAssertTrue(element("toast.saved").waitForExistence(timeout: 5), "Saved toast")
        shot("04-saved-toast")

        // Load: Pause › Load state… › slot 1
        settle(0.5)
        element("play.pause").tap()
        XCTAssertTrue(element("pause.load").waitForExistence(timeout: 5))
        element("pause.load").tap()
        settle(0.3)
        shot("05a-pause-pick-state")
        element("pause.slot.1").tap()
        XCTAssertTrue(waitForDisappearance(element("pause.resume"), timeout: 5), "Pause closes after loading")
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
        element("overlay.pause").tap()
        XCTAssertTrue(element("pause.quit").waitForExistence(timeout: 5))
        shot("06c-strawberry-pause-landscape")
        element("pause.quit").tap()
        XCUIDevice.shared.orientation = .portrait
        settle(1)
        shot("06d-library-with-continue")

        // Crabapple playing
        let coin = element("library.cover.AccuracyCoin")
        XCTAssertTrue(coin.waitForExistence(timeout: 10), "seeded AccuracyCoin.nes is listed")
        coin.tap()
        XCTAssertTrue(element("game.continue").waitForExistence(timeout: 5))
        element("game.continue").tap()
        XCTAssertTrue(element("play.rewind").waitForExistence(timeout: 10))
        settle(3) // also fills the rewind ring
        shot("07-crabapple-portrait")

        // Rewind held. The hold blocks the test, so the shot is taken right after release:
        // the rewound picture plus the "rewind · last N seconds kept" notice.
        element("play.rewind").press(forDuration: 1.5)
        shot("08-crabapple-rewind")

        // Pause in landscape
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("09a-crabapple-landscape")
        element("overlay.pause").tap()
        XCTAssertTrue(element("pause.resume").waitForExistence(timeout: 5))
        settle(0.7)
        shot("09b-pause-landscape")
        element("pause.quit").tap()
        XCUIDevice.shared.orientation = .portrait
        settle(1)

        // M4: Basket, a fruit library, Settings
        element("tab.basket").tap()
        XCTAssertTrue(element("basket.fruit.strawberry").waitForExistence(timeout: 5))
        settle(0.5)
        shot("10a-basket")
        element("basket.fruit.strawberry").tap()
        XCTAssertTrue(element("fruitLibrary.back").waitForExistence(timeout: 5))
        settle(0.5)
        shot("10b-strawberry-library")
        element("fruitLibrary.back").tap()

        element("tab.settings").tap()
        XCTAssertTrue(element("settings.appearance").waitForExistence(timeout: 5))
        settle(0.5)
        shot("11-settings")
    }

    // MARK: Helpers

    /// Settings › Appearance, then back to the Library tab.
    private func setAppearance(_ title: String) {
        element("tab.settings").tap()
        let picker = element("settings.appearance")
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        app.buttons[title].firstMatch.tap()
        element("tab.library").tap()
        settle(0.8)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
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

    private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }
}
