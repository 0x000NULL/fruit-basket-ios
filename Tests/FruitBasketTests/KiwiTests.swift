import FBCore
import XCTest
@testable import FruitBasket

/// Kiwi (PC Engine, CORE-ABI v1.3 mapped with v1.0 and v1.1 calls plus two extras): the fruit,
/// the region from the file name, the 6-button pad, the picture and a session (UI-SPEC §16).
final class KiwiTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "KiwiTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func hello() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "kiwi-hello", withExtension: "pce"), "kiwi-hello.pce not bundled")
        return try Data(contentsOf: url)
    }

    // MARK: The fruit

    func testKiwiIsNumberEighteenAndSavesTheBackupRAMAsSav() {
        XCTAssertEqual(Fruit.forExtension("pce"), .kiwi)
        XCTAssertEqual(Fruit.kiwi.number, 18)
        XCTAssertEqual(Fruit.kiwi.system, "PCE")
        XCTAssertEqual(Fruit.kiwi.consoles, "PCE · TG16")
        XCTAssertEqual(Fruit.kiwi.name, "Kiwi")
        XCTAssertEqual(Fruit.kiwi.slotAspect, 256.0 / 240.0, accuracy: 0.0001)
        let game = Game(fruit: .kiwi, url: URL(filePath: "/x/Kiwi/games/Quest (Japan).pce"))
        XCTAssertEqual(game.saveURL.lastPathComponent, "Quest (Japan).sav")
    }

    // MARK: Region

    func testRegionComesFromTheFileName() {
        XCTAssertTrue(KiwiRegion.isUS(fileName: "Bonk's Adventure (USA).pce"))
        XCTAssertTrue(KiwiRegion.isUS(fileName: "Hello.pce"), "no tag: US, the default")
        XCTAssertTrue(KiwiRegion.isUS(fileName: "Game (Japan, USA).pce"))
        XCTAssertTrue(KiwiRegion.isUS(fileName: "Game (World).pce"))
        XCTAssertFalse(KiwiRegion.isUS(fileName: "PC Genjin (Japan).pce"))
        XCTAssertFalse(KiwiRegion.isUS(fileName: "Game (J) [!].pce"))
        XCTAssertFalse(KiwiRegion.isUS(fileName: "Game (JAPAN) (Rev 1).pce"), "case-insensitive; other groups don't count")
        XCTAssertTrue(KiwiRegion.isUS(fileName: "Jackie Chan (Unl).pce"), "only whole items count")
    }

    // MARK: Picture

    /// Every dot clock lands in the base width, and a 224-242-line frame keeps its height: max
    /// 263 is overscan, not interlace (an Android CI catch; the old rule halved them).
    func testFramesKeepTheirLinesAndSqueezeToTheBaseWidth() throws {
        let display = try KiwiCore(rom: hello()).display
        for (w, h, lw, lh) in [(256, 240, 256, 240), (341, 224, 256, 224), (512, 242, 256, 242), (256, 263, 256, 263)] {
            let l = display.logicalSize(frameWidth: w, frameHeight: h)
            XCTAssertEqual(l.width, lw, "\(w)x\(h)")
            XCTAssertEqual(l.height, lh, "\(w)x\(h)")
        }
    }

    // MARK: Aspect

    /// tv_par 8/7 and no 4:3 flag: the Aspect row shows, with Kiwi's own titles and default key.
    func testAspectRowHasKiwisTitlesAndItsOwnDefault() {
        XCTAssertEqual(PixelAspect.square.title(for: .kiwi), "Square")
        XCTAssertEqual(PixelAspect.tv.title(for: .kiwi), "TV")
        XCTAssertEqual(PixelAspect.square.title(for: .mulberry), "8:7")
        XCTAssertNotEqual(PixelAspect.defaultsKey(for: .kiwi), PixelAspect.defaultsKey(for: .mulberry))
        let defaults = UserDefaults(suiteName: "KiwiTests-\(UUID().uuidString)")!
        defaults.set(PixelAspect.tv.rawValue, forKey: PixelAspect.defaultsKey(for: .mulberry))
        XCTAssertEqual(PixelAspect.current(defaults: defaults, fruit: .kiwi), .square, "the SNES choice doesn't carry over")
    }

    // MARK: Controls

    func testOverlayHasIIAndIOrTheAvenuePad() {
        for (size, safe) in [(CGSize(width: 393, height: 852), (top: CGFloat(59), leading: CGFloat(0), bottom: CGFloat(34), trailing: CGFloat(0))),
                             (CGSize(width: 852, height: 393), (top: 0, leading: 59, bottom: 21, trailing: 0))] {
            func bits(_ layout: OverlayLayout) -> Set<UInt32> {
                Set(layout.items.compactMap { item -> UInt32? in
                    if case .button(let bit) = item.control { return bit.rawValue }
                    return nil
                })
            }
            let two = OverlayLayout.make(fruit: .kiwi, size: size, safe: safe)
            XCTAssertEqual(bits(two), Set([InputMask.a, .b, .select, .start].map(\.rawValue)))
            XCTAssertEqual(two.items.first { $0.control == .button(.a) }?.label, "I")
            XCTAssertEqual(two.items.first { $0.control == .button(.start) }?.label, "Run")
            let six = OverlayLayout.make(fruit: .kiwi, size: size, safe: safe, sixButton: true)
            XCTAssertEqual(bits(six), Set([InputMask.a, .b, .x, .y, .l, .r, .select, .start].map(\.rawValue)))
            XCTAssertEqual(six.items.first { $0.control == .button(.x) }?.label, "III")
            XCTAssertEqual(six.items.first { $0.control == .button(.r) }?.label, "VI")
        }
    }

    // MARK: Session

    /// The Game sheet's Play on the seeded test ROM: the region and pad reach the core, the
    /// backup RAM is a battery save, and the Aspect row applies.
    func testPlayStartsASessionWithThePerGamePad() throws {
        let store = GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
        try hello().write(to: store.gamesFolder(.kiwi).appending(path: "kiwi-hello (Japan).pce"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .kiwi })
        UserDefaults.standard.set(true, forKey: LauncherPrefs.sixButtonKey(game))
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertTrue(session.sixButton)
        XCTAssertTrue(session.hasBatterySave)
        XCTAssertTrue(session.aspectApplies)
        launcher.quit()
    }
}
