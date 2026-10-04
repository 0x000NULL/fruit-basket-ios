import XCTest

/// Walks the M3 flows and attaches a screenshot at each step, named so the files sort and stay
/// comparable across milestones. Run with the FruitBasketScreenshots scheme, then
/// `scripts/export-screenshots.sh <xcresult> <outdir>`.
///
/// The app is launched with -fb-reset (clean Documents and defaults) and -fb-seed-test-roms
/// (hello.gba and AccuracyCoin.nes, bundled in Debug builds only).
final class ScreenshotTour: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        // -fb-ignore-controllers: the simulator presents the Mac keyboard as a game controller,
        // which would hide the touch overlay (and change the integer scale) in every shot.
        app.launchArguments = ["-fb-reset", "-fb-seed-test-roms", "-fb-ignore-controllers"]
        app.launch()
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testTour() throws {
        // 1. Library
        let hello = element("library.game.hello")
        XCTAssertTrue(hello.waitForExistence(timeout: 10), "seeded hello.gba is listed")
        shot("01-library")

        // 2. Strawberry playing, portrait
        hello.tap()
        XCTAssertTrue(element("play.pause").waitForExistence(timeout: 10))
        XCTAssertTrue(element("overlay.a").waitForExistence(timeout: 5), "touch controls are showing")
        settle(2)
        shot("02-strawberry-portrait")

        // 3. Pause open
        element("play.pause").tap()
        XCTAssertTrue(element("pause.resume").waitForExistence(timeout: 5))
        settle(0.7)
        shot("03-pause-portrait")

        // 4. Save state, then the Saved toast
        element("pause.save").tap()
        XCTAssertTrue(element("toast.saved").waitForExistence(timeout: 5), "Saved toast")
        shot("04-saved-toast")

        // 5. Load: Pause > Load state... > slot 1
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

        // 6. Strawberry landscape, both ways round (the cutout on each side)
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

        // 7. Crabapple playing
        let coin = element("library.game.AccuracyCoin")
        XCTAssertTrue(coin.waitForExistence(timeout: 10), "seeded AccuracyCoin.nes is listed")
        coin.tap()
        XCTAssertTrue(element("play.rewind").waitForExistence(timeout: 10))
        settle(3) // also fills the rewind ring
        shot("07-crabapple-portrait")

        // 8. Rewind held. The hold blocks the test, so the shot is taken right after release:
        // the rewound picture plus the "rewind · last N seconds kept" notice.
        element("play.rewind").press(forDuration: 1.5)
        shot("08-crabapple-rewind")

        // 9. Pause in landscape
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(1.5)
        shot("09a-crabapple-landscape")
        element("overlay.pause").tap()
        XCTAssertTrue(element("pause.resume").waitForExistence(timeout: 5))
        settle(0.7)
        shot("09b-pause-landscape")
    }

    // MARK: Helpers

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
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
