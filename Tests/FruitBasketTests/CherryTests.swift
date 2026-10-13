import FBCore
import XCTest
@testable import FruitBasket

/// Cherry (Master System / Game Gear, CORE-ABI v1.3 mapped with v1.0 and v1.1 calls plus
/// `create_named`): the fruit, Game Gear by name, the save rules and a session (UI-SPEC §17).
final class CherryTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "CherryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func hello() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "cherry-hello", withExtension: "sms"), "cherry-hello.sms not bundled")
        return try Data(contentsOf: url)
    }

    // MARK: The fruit

    func testCherryIsNumberSeventeenWithSMSAndGG() {
        XCTAssertEqual(Fruit.forExtension("sms"), .cherry)
        XCTAssertEqual(Fruit.forExtension("GG"), .cherry)
        XCTAssertEqual(Fruit.cherry.number, 17)
        XCTAssertEqual(Fruit.cherry.system, "SMS")
        XCTAssertEqual(Fruit.cherry.consoles, "SMS · GG")
        let sms = Game(fruit: .cherry, url: URL(filePath: "/x/Cherry/games/Quest (Japan).sms"))
        let gg = Game(fruit: .cherry, url: URL(filePath: "/x/Cherry/games/Quest.gg"))
        XCTAssertFalse(sms.isGameGear)
        XCTAssertTrue(gg.isGameGear)
        XCTAssertEqual(sms.slotAspect, 256.0 / 224.0, accuracy: 0.0001)
        XCTAssertEqual(gg.slotAspect, 160.0 / 144.0, accuracy: 0.0001)
        XCTAssertEqual(sms.saveBackupURL.lastPathComponent, "Quest (Japan).sav.bak")
        let store = GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
        XCTAssertEqual(store.systemLabel(sms), "SMS")
        XCTAssertEqual(store.systemLabel(gg), "GG")
    }

    /// The file name makes the same cart a Game Gear: 160x144, one port, square pixels, Start.
    func testGGNameMakesAGameGear() throws {
        let core = try CherryCore(rom: hello(), fileName: "Hello.gg")
        XCTAssertTrue(core.isGameGear)
        XCTAssertEqual(core.info.width, 160)
        XCTAssertEqual(core.info.height, 144)
        XCTAssertEqual(core.info.ports, 1)
        XCTAssertEqual(core.display.tvParNum, core.display.tvParDen)
        let layout = OverlayLayout.make(fruit: .cherry, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0), gameGear: true)
        XCTAssertEqual(layout.items.first { $0.control == .button(.start) }?.label, "Start")
        let sms = OverlayLayout.make(fruit: .cherry, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0))
        XCTAssertEqual(sms.items.first { $0.control == .button(.start) }?.label, "Pause")
        XCTAssertNil(sms.items.first { $0.control == .button(.select) }, "no Select on either")
    }

    // MARK: Saves

    /// Cart RAM is a save only once the game writes it, or when one was restored; a state load
    /// arms one backup.
    func testCartRAMIsASaveOnlyOnceWrittenAndALoadArmsTheBackup() throws {
        let core = try CherryCore(rom: hello())
        XCTAssertEqual(core.sramSize, 32_768)
        XCTAssertFalse(core.batterySaveKnown, "hello never writes cart RAM")
        XCTAssertFalse(core.consumeSaveBackup())
        try core.runFrame()
        let state = try core.saveState()
        try core.loadState(state)
        XCTAssertTrue(core.consumeSaveBackup(), "a load arms the backup")
        XCTAssertFalse(core.consumeSaveBackup(), "once")

        let restored = try CherryCore(rom: hello())
        try restored.writeSRAM(Data(repeating: 0x5A, count: 32_768))
        XCTAssertTrue(restored.batterySaveKnown, "a restored save is kept")
        XCTAssertThrowsError(try restored.writeSRAM(Data(count: 8_192))) { XCTAssertEqual($0 as? CoreError, .save) }
    }

    func testBackUpSaveCopiesTheCurrentFileOnce() throws {
        let store = GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
        let game = Game(fruit: .cherry, url: store.gamesFolder(.cherry).appending(path: "Quest.sms"))
        store.backUpSave(for: game)
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.saveBackupURL.path(percentEncoded: false)), "nothing to keep")
        try store.writeSave(Data([1, 2, 3]), for: game)
        store.backUpSave(for: game)
        try store.writeSave(Data([4, 5, 6]), for: game)
        XCTAssertEqual(try Data(contentsOf: game.saveBackupURL), Data([1, 2, 3]))
        XCTAssertEqual(try Data(contentsOf: game.saveURL), Data([4, 5, 6]))
    }

    // MARK: Session

    /// The Game sheet's Play on the seeded test ROM: a Master System with the Aspect row and no
    /// battery save yet (hello never writes cart RAM).
    func testPlayStartsASessionWithNoSaveYet() throws {
        let store = GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
        try hello().write(to: store.gamesFolder(.cherry).appending(path: "cherry-hello.sms"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .cherry })
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertFalse(session.isGameGear)
        XCTAssertFalse(session.hasBatterySave)
        XCTAssertTrue(session.aspectApplies)
        launcher.quit()
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.saveURL.path(percentEncoded: false)), "no .sav for a cart that never wrote its RAM")
    }
}
