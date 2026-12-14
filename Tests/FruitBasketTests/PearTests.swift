import FBCore
import XCTest
@testable import FruitBasket

/// Pear (Nintendo DS, CORE-ABI v1.2): the fruit, the two screens and their layouts, the stylus
/// mapping, the save that restores before the core knows its size, and the lid.
final class PearTests: XCTestCase {
    private func rom() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "pear-hello", withExtension: "nds"), "pear-hello.nds not bundled")
        return try Data(contentsOf: url)
    }

    private let top = CoreScreen(x: 0, y: 0, width: 256, height: 192, touch: false)
    private let bottom = CoreScreen(x: 0, y: 192, width: 256, height: 192, touch: true)
    private var ds: [CoreScreen] { [top, bottom] }

    // MARK: The fruit

    func testNDSIsPearNumberTenAndSavesAsSav() {
        XCTAssertEqual(Fruit.forExtension("nds"), .pear)
        XCTAssertEqual(Fruit.forExtension("NDS"), .pear)
        XCTAssertEqual(Fruit.pear.number, 10)
        XCTAssertEqual(Fruit.pear.system, "DS")
        XCTAssertEqual(Fruit.pear.name, "Pear")
        let game = Game(fruit: .pear, url: URL(filePath: "/x/Pear/games/Quest.nds"))
        XCTAssertEqual(game.saveURL.lastPathComponent, "Quest.sav")
        XCTAssertEqual(Fruit.pear.slotAspect, 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertFalse(GrowingFruit.all.contains { $0.name == "Pear" }, "Pear is in the app, not still growing")
    }

    // MARK: FbScreens

    /// C's `screen[4]` arrives as a tuple; only the first `count` entries are screens.
    func testScreensListTakesCountEntries() {
        let rect = { (y: UInt32, touch: UInt32) in FbScreenRect(x: 0, y: y, w: 256, h: 192, touch: touch) }
        let two = FbScreens(count: 2, screen: (rect(0, 0), rect(192, 1), rect(7, 1), FbScreenRect()))
        XCTAssertEqual(CoreScreen.list(two), ds)
        let tooMany = FbScreens(count: 9, screen: (rect(0, 0), rect(192, 1), rect(7, 1), rect(9, 0)))
        XCTAssertEqual(CoreScreen.list(tooMany).count, 4, "never past FB_MAX_SCREENS")
        XCTAssertEqual(CoreScreen.list(FbScreens()), [])
    }

    // MARK: Layouts (iPhone 15, @3x, device pixels)

    /// Portrait stacks the screens as the frame does, at 4x in the region above the controls.
    func testPortraitStacksAt4x() {
        let overlay = OverlayLayout.make(fruit: .pear, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0))
        let regionHeight = 852 - 34 - overlay.reservedBottom - (59 + 44)
        let layout = ScreenLayout.fit(screens: ds, arrangement: .stacked, in: CGSize(width: 393 * 3, height: regionHeight * 3), mode: .integer)
        XCTAssertEqual(layout.scale, 4)
        let t = layout.placements[0].rect
        let b = layout.placements[1].rect
        XCTAssertEqual(t.size, CGSize(width: 1024, height: 768))
        XCTAssertEqual(b.size, CGSize(width: 1024, height: 768))
        XCTAssertEqual(b.minY, t.maxY, "touching, as in the frame")
        XCTAssertEqual(b.minX, t.minX)
        XCTAssertEqual(t.minX, ((1179 - 1024) / 2.0).rounded(.down), "centred")
        XCTAssertEqual(layout.touchPlacement?.screen, bottom)
    }

    /// Landscape Top large: the top screen at 3x and the touch screen beside it at 2x, both
    /// clear of the controls; Side by side fits 2x.
    func testLandscapeArrangementsClearTheControls() {
        let size = CGSize(width: 852, height: 393)
        let safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (0, 59, 21, 0)
        let overlay = OverlayLayout.make(fruit: .pear, size: size, safe: safe)
        let region = overlay.clearRegion(in: CGRect(x: 59, y: 0, width: 852 - 118, height: 393 - 21), screenWidth: size.width)
        let drawable = CGSize(width: region.width * 3, height: region.height * 3)

        let large = ScreenLayout.fit(screens: ds, arrangement: .topLarge, in: drawable, mode: .integer)
        XCTAssertEqual(large.scale, 3, "region \(region)")
        XCTAssertEqual(large.placements[0].rect.size, CGSize(width: 768, height: 576))
        XCTAssertEqual(large.placements[1].rect.size, CGSize(width: 512, height: 384), "half of 3x rounds up to 2x")
        XCTAssertEqual(large.placements[1].rect.minX, large.placements[0].rect.maxX)
        XCTAssertEqual(large.placements[1].rect.maxY, large.placements[0].rect.maxY, "bottom-aligned")

        let side = ScreenLayout.fit(screens: ds, arrangement: .sideBySide, in: drawable, mode: .integer)
        XCTAssertEqual(side.scale, 2)
        XCTAssertEqual(side.placements[1].rect.minX, side.placements[0].rect.maxX)
        XCTAssertEqual(side.placements[1].rect.minY, side.placements[0].rect.minY)

        for layout in [large, side] {
            for placement in layout.placements {
                let r = placement.rect
                let points = CGRect(x: region.minX + r.minX / 3, y: region.minY + r.minY / 3, width: r.width / 3, height: r.height / 3)
                for item in overlay.items {
                    XCTAssertFalse(points.intersects(item.frame), "\(item.label) covers a screen")
                }
            }
        }
    }

    func testFillKeepsEachScreensShape() {
        let layout = ScreenLayout.fit(screens: ds, arrangement: .topLarge, in: CGSize(width: 2000, height: 900), mode: .fill)
        XCTAssertEqual(layout.scale, 0)
        let t = layout.placements[0].rect
        let b = layout.placements[1].rect
        XCTAssertEqual(t.width / t.height, 4.0 / 3.0, accuracy: 0.01)
        XCTAssertEqual(b.width, (t.width / 2).rounded(.down), accuracy: 1)
        XCTAssertLessThanOrEqual(b.maxX, 2000)
        XCTAssertLessThanOrEqual(t.maxY, 900)
    }

    // MARK: Touch mapping

    func testTouchMapsToBottomScreenPixels() {
        let layout = ScreenLayout.fit(screens: ds, arrangement: .stacked, in: CGSize(width: 1024, height: 1536), mode: .integer)
        XCTAssertEqual(layout.scale, 4)
        let b = layout.placements[1].rect
        let mid = layout.touchPixel(at: CGPoint(x: b.midX, y: b.midY))
        XCTAssertEqual(mid?.x, 128)
        XCTAssertEqual(mid?.y, 96)
        let corner = layout.touchPixel(at: CGPoint(x: b.minX + 1, y: b.minY + 1))
        XCTAssertEqual(corner?.x, 0)
        XCTAssertEqual(corner?.y, 0)
        XCTAssertNil(layout.touchPixel(at: CGPoint(x: 10, y: 10)), "the top screen takes no touches")
        let past = layout.touchPixel(at: CGPoint(x: b.maxX + 50, y: b.maxY + 50), clamp: true)
        XCTAssertEqual(past?.x, 255, "a stylus sliding off stays on the edge")
        XCTAssertEqual(past?.y, 191)
    }

    /// v1.2 rule f: the touch screen is found by its flag, not its index.
    func testTouchScreenIsFoundByItsFlag() {
        let swapped = [CoreScreen(x: 0, y: 0, width: 256, height: 192, touch: true),
                       CoreScreen(x: 0, y: 192, width: 256, height: 192, touch: false)]
        let layout = ScreenLayout.fit(screens: swapped, arrangement: .stacked, in: CGSize(width: 256, height: 384), mode: .integer)
        XCTAssertEqual(layout.touchPlacement?.screen.y, 0)
        XCTAssertNotNil(layout.touchPixel(at: CGPoint(x: 5, y: 5)))
        XCTAssertNil(layout.touchPixel(at: CGPoint(x: 5, y: 300)))
    }

    /// The view maps its points through the drawable's proportions, whatever the display scale.
    func testScreenMapScalesViewPointsToTheDrawable() {
        let map = ScreenMap()
        let drawable = CGSize(width: 1024, height: 1536)
        map.update(ScreenLayout.fit(screens: ds, arrangement: .stacked, in: drawable, mode: .integer), drawable: drawable)
        let pixel = map.touchPixel(at: CGPoint(x: 341.333 / 2, y: 512 * 0.75), in: CGSize(width: 341.333, height: 512))
        XCTAssertEqual(pixel?.x, 128)
        XCTAssertEqual(pixel?.y, 96)
    }

    func testLandscapeChoiceDefaultsToTopLargeAndPersists() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "PearTests-\(UUID().uuidString)"))
        XCTAssertEqual(ScreenArrangement.landscape(defaults: defaults), .topLarge)
        defaults.set(ScreenArrangement.sideBySide.rawValue, forKey: ScreenArrangement.landscapeKey)
        XCTAssertEqual(ScreenArrangement.landscape(defaults: defaults), .sideBySide)
        defaults.set(ScreenArrangement.stacked.rawValue, forKey: ScreenArrangement.landscapeKey)
        XCTAssertEqual(ScreenArrangement.landscape(defaults: defaults), .topLarge, "stacked isn't a landscape choice")
    }

    // MARK: Saves (v1.2 rules a and b)

    /// The cold boot restores a `.sav` although the core reports size 0 until the chip is
    /// sized; an odd-sized file (e.g. a DeSmuME .dsv with its footer) is ignored and the game
    /// still boots.
    func testBootRestoresASaveBeforeTheSizeIsKnown() throws {
        let documents = FileManager.default.temporaryDirectory.appending(path: "PearTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: documents) }
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let store = GameStore(documents: documents)
        let rom = try rom()
        let dest = store.gamesFolder(.pear).appending(path: "pear-hello.nds")
        try rom.write(to: dest)
        let game = Game(fruit: .pear, url: dest)
        let states = StateStore(documents: documents, fruit: .pear, romSHA1: StateStore.sha1Hex(rom))

        let save = Data((0..<8192).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        try store.writeSave(save, for: game)
        let (core, _) = try GameSession.boot(game: game, rom: rom, store: store, states: states)
        XCTAssertEqual(core.sramSize, 8192, "the save sized the chip")
        XCTAssertEqual(core.readSRAM(), save)

        try store.writeSave(Data(repeating: 0x5A, count: 8192 + 122), for: game)
        let (odd, _) = try GameSession.boot(game: game, rom: rom, store: store, states: states)
        XCTAssertEqual(odd.sramSize, 0, "a non-standard size is refused and leaves the chip unsized")
        XCTAssertNoThrow(try odd.runFrame())
    }

    // MARK: Lid and stylus (v1.2 rules d and e)

    func testLidShutBlackensTheFrameAndOpeningRestoresIt() throws {
        let core = try PearCore(rom: rom())
        for _ in 0..<30 { try core.runFrame() }
        core.setLid(closed: true)
        try core.runFrame()
        let px = UnsafeBufferPointer(start: core.framebuffer, count: core.framebufferByteCount)
        func isOpaqueBlack(_ i: Int) -> Bool {
            let rgb: Bool = px[i] == 0 && px[i + 1] == 0 && px[i + 2] == 0
            return rgb && px[i + 3] == 255
        }
        XCTAssertTrue(stride(from: 0, to: px.count, by: 4).allSatisfy(isOpaqueBlack),
                      "lid shut: a black frame, A = 255")
        core.setLid(closed: false)
        for _ in 0..<10 { try core.runFrame() }
        let after = UnsafeBufferPointer(start: core.framebuffer, count: core.framebufferByteCount)
        func isLit(_ i: Int) -> Bool {
            let r: Bool = after[i] != 0
            let g: Bool = after[i + 1] != 0
            return r || g || after[i + 2] != 0
        }
        XCTAssertTrue(stride(from: 0, to: after.count, by: 4).contains(where: isLit),
                      "opening the lid brings the picture back")
    }

    func testTouchSurvivesAStateLoad() throws {
        let core = try PearCore(rom: rom())
        for _ in 0..<10 { try core.runFrame() }
        let state = try core.saveState()
        core.setTouch((x: 100, y: 50))
        XCTAssertNoThrow(try core.loadState(state))
        core.setTouch(nil)
        core.setTouch((x: 999, y: -4)) // off the screen lifts the pen
        XCTAssertNoThrow(try core.runFrame())
    }
}
