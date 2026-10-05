import XCTest
@testable import FruitBasket

/// Olive app-side logic: DMG palettes, the palette choice, and the CGB header flag.
final class OliveTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "OliveTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private let game = Game(fruit: .olive, url: URL(fileURLWithPath: "/x/Olive/games/Tetris.gb"))
    private let other = Game(fruit: .olive, url: URL(fileURLWithPath: "/x/Olive/games/Kirby.gb"))

    /// The shades come from the Olive mocks; Pea soup must match olive-ffi's PEA_SOUP.
    func testPaletteBytes() {
        XCTAssertEqual(DMGPalette.peaSoup.rgb, [0x9B, 0xBC, 0x0F, 0x8B, 0xAC, 0x0F, 0x30, 0x62, 0x30, 0x0F, 0x38, 0x0F])
        for palette in DMGPalette.allCases {
            XCTAssertEqual(palette.rgb.count, 12, palette.title)
        }
        XCTAssertEqual(DMGPalette.allCases.map(\.title), ["Pea soup", "Pocket", "Backlight", "Paper"])
    }

    func testDefaultIsPeaSoup() {
        XCTAssertEqual(DMGPalette.current(for: game, defaults: defaults), .peaSoup)
    }

    func testThisGameOnlyAndEveryGame() {
        DMGPalette.choose(.pocket, for: game, everyGame: false, defaults: defaults)
        XCTAssertEqual(DMGPalette.current(for: game, defaults: defaults), .pocket)
        XCTAssertEqual(DMGPalette.current(for: other, defaults: defaults), .peaSoup, "another game is unaffected")

        DMGPalette.choose(.paper, for: other, everyGame: true, defaults: defaults)
        XCTAssertEqual(DMGPalette.current(for: other, defaults: defaults), .paper)
        XCTAssertEqual(DMGPalette.current(for: game, defaults: defaults), .pocket, "a game's own choice wins")

        DMGPalette.choose(.backlight, for: game, everyGame: true, defaults: defaults)
        XCTAssertEqual(DMGPalette.current(for: game, defaults: defaults), .backlight, "every-game clears its own choice")
    }

    /// Header byte 0x143: 0x80 (works on both) and 0xC0 (Color only) are Color games.
    func testHeaderColorFlag() {
        var rom = Data(repeating: 0, count: 0x150)
        XCTAssertFalse(GameBoyHeader.isColor(rom))
        rom[0x143] = 0x80
        XCTAssertTrue(GameBoyHeader.isColor(rom))
        rom[0x143] = 0xC0
        XCTAssertTrue(GameBoyHeader.isColor(rom))
        XCTAssertFalse(GameBoyHeader.isColor(Data(repeating: 0, count: 0x100)), "too short to have a header")
    }

    func testBundledAcid2HeadersMatchTheCore() throws {
        let dmg = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "dmg-acid2", withExtension: "gb"))
        let cgb = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "cgb-acid2", withExtension: "gbc"))
        XCTAssertFalse(GameBoyHeader.isColor(fileAt: dmg))
        XCTAssertTrue(GameBoyHeader.isColor(fileAt: cgb))
        XCTAssertEqual(try OliveCore(rom: Data(contentsOf: cgb)).isColor, GameBoyHeader.isColor(fileAt: cgb))
    }

    func testOliveFruitFacts() {
        XCTAssertEqual(Fruit.forExtension("gb"), .olive)
        XCTAssertEqual(Fruit.forExtension("GBC"), .olive)
        XCTAssertEqual(Fruit.olive.number, 9)
        XCTAssertEqual(Fruit.olive.consoles, "GB · GBC")
        XCTAssertEqual(Fruit.olive.slotAspect, 10.0 / 9.0, accuracy: 1e-9)
        XCTAssertFalse(GrowingFruit.all.contains { $0.name == "Olive" }, "Olive is built in on this branch")
    }
}
