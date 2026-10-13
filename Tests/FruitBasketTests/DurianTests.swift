import FBCore
import XCTest
@testable import FruitBasket

/// Durian (Neo Geo, CORE-ABI v1.4): the fruit, zip sets in the Library and the importer, a
/// clone's parent, game_id-keyed saves and states, the machine settings and the overlay
/// (UI-SPEC §18).
final class DurianTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "DurianTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func bundled(_ name: String, _ ext: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: ext), "\(name).\(ext) not bundled")
    }

    private func store() -> GameStore {
        GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
    }

    private func clearDefaults(_ games: [Game]) {
        for game in games {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }

    // MARK: The fruit

    func testDurianIsNumberTwentyOne() {
        XCTAssertEqual(Fruit.durian.number, 21)
        XCTAssertEqual(Fruit.durian.system, "Neo Geo")
        XCTAssertEqual(Fruit.forExtension("neo"), .durian)
        XCTAssertNil(Fruit.forExtension("zip"), "zips are routed by the importer")
        XCTAssertEqual(Fruit.durian.slotAspect, 4.0 / 3.0, accuracy: 0.0001)
    }

    // MARK: Sets

    func testNeoGeoZipsAreToldByTheirPROM() {
        XCTAssertTrue(DurianLibrary.isNeoGeoSet(memberNames: ["201-p1.p1", "201-s1.s1"]))
        XCTAssertTrue(DurianLibrary.isNeoGeoSet(memberNames: ["x/game.sp2"]))
        XCTAssertTrue(DurianLibrary.isNeoGeoSet(memberNames: ["mslug-p1.bin"]))
        XCTAssertFalse(DurianLibrary.isNeoGeoSet(memberNames: ["Quest (USA).gba"]))
        XCTAssertTrue(DurianLibrary.isBIOS(URL(filePath: "/x/NEOGEO.ZIP")))
    }

    func testSetNamesAndParentsFromTheCentralDirectory() throws {
        let zip = try bundled("durian-hello", "zip")
        let clone = try bundled("durian-helloc", "zip")
        XCTAssertEqual(DurianLibrary.setName(zip), "durianhello")
        XCTAssertEqual(DurianLibrary.parentSet(zip), "")
        XCTAssertEqual(DurianLibrary.setName(clone), "durianhelloc")
        XCTAssertEqual(DurianLibrary.parentSet(clone), "durianhello")
        XCTAssertEqual(DurianLibrary.setName(try bundled("durian-hello", "neo")), "", "not a zip")
    }

    /// Import keeps a set whole, skips the BIOS set, and the Library lists zips and .neo files.
    /// A clone flags its missing parent until the parent arrives, renamed or not.
    func testImportListAndMissingParent() throws {
        let store = store()
        let picked = root.appending(path: "picked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        let clone = picked.appending(path: "durian-helloc.zip")
        try FileManager.default.copyItem(at: bundled("durian-helloc", "zip"), to: clone)
        let bios = picked.appending(path: "neogeo.zip")
        try FileManager.default.copyItem(at: bundled("durian-hello", "zip"), to: bios)
        let result = store.importFiles([clone, bios])
        XCTAssertEqual(result.imported, ["durian-helloc.zip"])
        XCTAssertEqual(result.skipped, ["neogeo.zip: not needed, Durian has its own BIOS"])
        let game = try XCTUnwrap(store.games.first { $0.fruit == .durian })
        defer { clearDefaults(store.games) }
        XCTAssertEqual(game.url.lastPathComponent, "durian-helloc.zip", "kept whole")
        XCTAssertEqual(DurianLibrary.missingParent(of: game, store: store), "durianhello")

        // The parent, under any name: found by its set name.
        try FileManager.default.copyItem(at: bundled("durian-hello", "zip"),
                                         to: store.gamesFolder(.durian).appending(path: "Durian Hello 2.zip"))
        store.rescan()
        let clonesGame = try XCTUnwrap(store.games.first { $0.url.lastPathComponent == "durian-helloc.zip" })
        XCTAssertNil(DurianLibrary.missingParent(of: clonesGame, store: store))
        XCTAssertEqual(DurianLibrary.files(for: clonesGame, store: store).map(\.lastPathComponent),
                       ["durian-helloc.zip", "Durian Hello 2.zip"])
    }

    // MARK: Session

    /// Play boots the clone with its parent, keys the save on the game_id and runs the
    /// game's machine; a clone without its parent says which zip it needs.
    func testPlayKeysOnTheGameIDAndNeedsTheParent() throws {
        let store = store()
        let folder = store.gamesFolder(.durian)
        try FileManager.default.copyItem(at: bundled("durian-helloc", "zip"), to: folder.appending(path: "Clone.zip"))
        store.rescan()
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        let clone = try XCTUnwrap(store.games.first { $0.fruit == .durian })
        defer { clearDefaults(store.games) }
        launcher.play(clone)
        XCTAssertEqual(launcher.failure, "Clone needs durianhello.zip in Durian/games.")
        XCTAssertNil(launcher.playing)

        launcher.failure = nil
        try FileManager.default.copyItem(at: bundled("durian-hello", "zip"), to: folder.appending(path: "durian-hello.zip"))
        store.rescan()
        UserDefaults.standard.set(1, forKey: NeoSettings.systemKey(clone))
        launcher.play(clone)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertEqual(session.romSHA1, "durianhelloc")
        XCTAssertEqual(clone.saveURL.lastPathComponent, "durianhelloc.sav", "the desktop's <set>.sav")
        XCTAssertTrue(session.hasBatterySave)
        XCTAssertTrue(session.isNeoAES)
        XCTAssertFalse(session.aspectApplies, "4:3 wins over tv_par 56/57")
        launcher.quit()
        XCTAssertTrue(FileManager.default.fileExists(atPath: clone.saveURL.path(percentEncoded: false)))
    }

    // MARK: Controls

    func testOverlayHasTheArcAndCoinOrSelect() {
        let size = CGSize(width: 393, height: 852)
        let safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (59, 0, 34, 0)
        let mvs = OverlayLayout.make(fruit: .durian, size: size, safe: safe)
        func label(_ l: OverlayLayout, _ bit: InputMask) -> String? { l.items.first { $0.control == .button(bit) }?.label }
        XCTAssertEqual(label(mvs, .b), "A", "A is south")
        XCTAssertEqual(label(mvs, .a), "B", "B is east")
        XCTAssertEqual(label(mvs, .y), "C", "C is west")
        XCTAssertEqual(label(mvs, .x), "D", "D is north")
        XCTAssertEqual(label(mvs, .l), "Coin")
        XCTAssertNil(label(mvs, .select))
        let aes = OverlayLayout.make(fruit: .durian, size: size, safe: safe, neoAES: true)
        XCTAssertEqual(label(aes, .select), "Select")
        XCTAssertNil(label(aes, .l), "an AES has no coin slot")
    }

    func testSettingsDefaultToMVSUSAWithoutFreePlay() {
        let game = Game(fruit: .durian, url: URL(filePath: "/x/Durian/games/mslug.zip"))
        let defaults = UserDefaults(suiteName: "DurianTests-\(UUID().uuidString)")!
        XCTAssertEqual(NeoSettings.load(for: game, defaults: defaults), NeoSettings(system: .mvs, region: .usa, freePlay: false))
        defaults.set(2, forKey: NeoSettings.regionKey(game))
        defaults.set(true, forKey: NeoSettings.freePlayKey(game))
        XCTAssertEqual(NeoSettings.load(for: game, defaults: defaults).region, .europe)
        XCTAssertTrue(NeoSettings.load(for: game, defaults: defaults).freePlay)
    }
}
