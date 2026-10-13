import FBCore
import XCTest
@testable import FruitBasket

/// Coconut (Atari 2600, CORE-ABI v1.3 with the 4:3 flag and `set_axes`): the fruit, the 4:3
/// picture, the console switches, controls and a session (UI-SPEC §15).
final class CoconutTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "CoconutTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func hello() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "coconut-hello", withExtension: "a26"), "coconut-hello.a26 not bundled")
        return try Data(contentsOf: url)
    }

    // MARK: The fruit

    func testCoconutIsNumberTwentyTwoAndTakesA26Only() {
        XCTAssertEqual(Fruit.forExtension("a26"), .coconut)
        XCTAssertEqual(Fruit.forExtension("A26"), .coconut)
        XCTAssertNotEqual(Fruit.forExtension("bin"), .coconut, "a lone .bin is a PS1 disc image")
        XCTAssertEqual(Fruit.coconut.number, 22)
        XCTAssertEqual(Fruit.coconut.system, "2600")
        XCTAssertEqual(Fruit.coconut.consoles, "2600")
        XCTAssertEqual(Fruit.coconut.name, "Coconut")
        XCTAssertEqual(Fruit.coconut.slotAspect, 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertFalse(GrowingFruit.all.contains { $0.name == "Coconut" }, "Coconut is in the app, not still growing")
    }

    // MARK: Picture

    /// Portrait on an iPhone 15 (@3x): the 160x206 window stretched to 4:3, at 4x on its height.
    func testPortraitIsAnIntegerScaled43Rectangle() throws {
        let core = try CoconutCore(rom: hello())
        XCTAssertTrue(core.display.aspect43)
        let overlay = OverlayLayout.make(fruit: .coconut, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0))
        let regionHeight = 852 - 34 - overlay.reservedBottom - (59 + 44)
        let p = core.display.picture(frameWidth: 160, frameHeight: 206, par: 1)
        XCTAssertEqual(p.native.width, 160)
        XCTAssertEqual(p.native.height, 206)
        let fit = PictureLayout.fit(native: p.native, par: p.par, in: CGSize(width: 393 * 3, height: regionHeight * 3), mode: .integer)
        XCTAssertEqual(fit.scale, 4)
        XCTAssertEqual(fit.rect.height, 824)
        XCTAssertEqual(fit.rect.width / fit.rect.height, 4.0 / 3.0, accuracy: 0.001)
    }

    // MARK: Console switches

    func testSwitchesStartAtTheCoresDefaultsAndFlip() {
        var switches = ConsoleSwitches()
        XCTAssertEqual(ConsoleSwitches.Toggle.allCases.map { switches.label($0) }, ["Left B", "Right B", "Colour"])
        switches.flip(.leftDifficulty)
        switches.flip(.tvType)
        XCTAssertEqual(ConsoleSwitches.Toggle.allCases.map { switches.label($0) }, ["Left A", "Right B", "B&W"])
        XCTAssertTrue(switches.isOn(.leftDifficulty))
        XCTAssertFalse(switches.isOn(.rightDifficulty))
        XCTAssertEqual(ConsoleSwitches.Toggle.allCases.map(\.bit), [.l, .r, .x])
        XCTAssertEqual(ConsoleSwitches.bits, [.l, .r, .x])
    }

    /// A flip presses its bit on top of the held buttons and lets it go: the core keeps running,
    /// and the wrapper's mirror follows. Positions survive a reset and a state load.
    func testFlipThroughTheCore() throws {
        let core = try CoconutCore(rom: hello())
        core.setInput(port: 0, mask: .a)
        core.flip(.rightDifficulty)
        XCTAssertTrue(core.switches.rightA)
        for _ in 0..<10 { try core.runFrame() }
        let state = try core.saveState()
        try core.reset()
        try core.loadState(state)
        XCTAssertTrue(core.switches.rightA, "host inputs survive reset and state load")
        XCTAssertEqual(core.sramSize, 0)
        XCTAssertThrowsError(try core.writeSRAM(Data(count: 16))) { XCTAssertEqual($0 as? CoreError, .save) }
    }

    // MARK: Controls

    /// The left stick stays the joystick (the usual mapping) and also reaches `set_axes`, for
    /// paddles; the shoulders map to L/R, which the session strips for Coconut.
    func testControllerKeepsTheStickAsJoystickAndReportsAxes() {
        var pad = PadSnapshot()
        pad.stickX = -1
        pad.east = true
        let mask = ControllerMapping.mask(pad)
        XCTAssertTrue(mask.isSuperset(of: [.left, .a]))
        XCTAssertEqual(ControllerMapping.axes(pad)[0], -32767)
    }

    // MARK: Session

    /// What the Game sheet's Play does on the seeded test ROM: a session starts with no save,
    /// no Aspect row (the 4:3 flag wins over tv_par 103/60), and Pause's switches flip.
    func testPlayStartsASessionAndFlipsTheSwitches() throws {
        let store = GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
        try hello().write(to: store.gamesFolder(.coconut).appending(path: "coconut-hello.a26"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .coconut })
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertFalse(session.hasBatterySave)
        XCTAssertFalse(session.aspectApplies)
        XCTAssertEqual(session.consoleSwitches, ConsoleSwitches())
        session.flip(.leftDifficulty)
        XCTAssertTrue(session.consoleSwitches.leftA)
        launcher.quit()
    }
}
