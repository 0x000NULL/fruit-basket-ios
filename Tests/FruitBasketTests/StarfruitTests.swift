import FBCore
import XCTest
@testable import FruitBasket

/// Starfruit (Nintendo 64, CORE-ABI v1.5): the fruit, the app's game_id against the core's in
/// every byte order, a session on the frame queue, the two saves, the pak setting, the overlay
/// and the controller mapping (UI-SPEC §21).
final class StarfruitTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "StarfruitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func helloURL() throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: "starfruit-hello", withExtension: "z64"), "starfruit-hello.z64 not bundled")
    }

    private func store() -> GameStore {
        GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
    }

    /// Clears what a test's games left in UserDefaults (the game_id cache, the pak).
    private func forget(_ game: Game) {
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// The image in another byte order: `.v64` swaps each 16-bit pair, `.n64` reverses each word.
    private func reordered(_ z64: Data, _ ext: String) -> Data {
        var bytes = [UInt8](z64)
        switch ext {
        case "v64":
            for i in stride(from: 0, to: bytes.count - 1, by: 2) { bytes.swapAt(i, i + 1) }
        case "n64":
            for i in stride(from: 0, to: bytes.count - 3, by: 4) {
                bytes.swapAt(i, i + 3)
                bytes.swapAt(i + 1, i + 2)
            }
        default:
            break
        }
        return Data(bytes)
    }

    /// One hello in `Starfruit/games`, in the given byte order, listed.
    private func installHello(_ store: GameStore, ext: String = "z64") throws -> Game {
        let data = reordered(try Data(contentsOf: helloURL()), ext)
        try data.write(to: store.gamesFolder(.starfruit).appending(path: "starfruit-hello.\(ext)"))
        store.rescan()
        return try XCTUnwrap(store.games.first { $0.fruit == .starfruit })
    }

    // MARK: The fruit

    func testStarfruitIsNumberFiveOnTheFrameQueue() {
        XCTAssertEqual(Fruit.starfruit.number, 5)
        XCTAssertEqual(Fruit.starfruit.system, "N64")
        XCTAssertEqual(Fruit.starfruit.consoles, "N64")
        for ext in ["z64", "N64", "v64"] {
            XCTAssertEqual(Fruit.forExtension(ext), .starfruit, ext)
        }
        XCTAssertEqual(Fruit.starfruit.slotAspect, 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertTrue(Fruit.starfruit.usesFrameQueue)
        XCTAssertFalse(GrowingFruit.all.contains { $0.name == "Starfruit" }, "Starfruit is in the app, not still growing")
    }

    // MARK: The game_id (CORE-ABI v1.5 rule (c))

    /// The app reads the id from the header without a core, and it matches the core's for every
    /// byte order, so a .z64 and a .v64 share saves and states.
    func testTheAppsGameIDMatchesTheCoreInEveryByteOrder() throws {
        let z64 = try Data(contentsOf: helloURL())
        for ext in ["z64", "v64", "n64"] {
            let data = reordered(z64, ext)
            let url = root.appending(path: "hello.\(ext)")
            try data.write(to: url)
            XCTAssertEqual(StarfruitLibrary.gameID(of: url), CoreTests.n64HelloGameID, ext)
            let core = try StarfruitCore(rom: data)
            XCTAssertEqual(core.gameID, CoreTests.n64HelloGameID, ext)
        }
        let gba = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "hello", withExtension: "gba"))
        XCTAssertNil(StarfruitLibrary.gameID(of: gba), "no N64 byte-order word")
    }

    func testGameIDsFromTheHeader() {
        var header = [UInt8](repeating: 0, count: 0x40)
        header[0x10...0x13] = [0x63, 0x5A, 0x2B, 0xFF]
        header[0x14...0x17] = [0x01, 0x02, 0x03, 0x04]
        header[0x3B...0x3E] = Array("NSME".utf8)[...]
        XCTAssertEqual(StarfruitLibrary.gameID(header: header) { nil }, "nsme-635a2bff", "Super Mario 64's shape")
        header[0x3B...0x3E] = [0x4E, 0x00, 0x00, 0x00]
        XCTAssertEqual(StarfruitLibrary.gameID(header: header) { nil }, "n64-635a2bff01020304", "a blank game code")
        header[0x10...0x17] = [0, 0, 0, 0, 0, 0, 0, 0]
        XCTAssertEqual(StarfruitLibrary.gameID(header: header) { [] }, "n64-cbf29ce484222325", "zero CRCs: the image's hash")
        XCTAssertNil(StarfruitLibrary.gameID(header: [0x80, 0x37]) { nil }, "too short")
        XCTAssertEqual(StarfruitLibrary.byteOrder(of: [0x80, 0x37, 0x12, 0x40]), .big)
        XCTAssertEqual(StarfruitLibrary.byteOrder(of: [0x37, 0x80, 0x40, 0x12]), .byteSwapped)
        XCTAssertEqual(StarfruitLibrary.byteOrder(of: [0x40, 0x12, 0x37, 0x80]), .little)
        XCTAssertNil(StarfruitLibrary.byteOrder(of: [0, 0, 0, 0]))
    }

    /// The saves are named by the game_id, beside the game: the desktop's save stem.
    func testSavesAreNamedByTheGameID() throws {
        let store = store()
        let game = try installHello(store, ext: "v64")
        defer { forget(game) }
        XCTAssertEqual(game.saveURL.lastPathComponent, "\(CoreTests.n64HelloGameID).sav")
        XCTAssertEqual(StarfruitLibrary.pakURL(for: game).lastPathComponent, "\(CoreTests.n64HelloGameID).mpk")
        XCTAssertEqual(game.saveURL.deletingLastPathComponent(), store.gamesFolder(.starfruit))
    }

    // MARK: Play

    /// Play on hello: the frame queue at depth 2, states under the game_id, an auto.state on
    /// Quit, and no .sav or .mpk (hello never touches either).
    func testPlayRunsOnTheQueueKeyedOnTheGameID() throws {
        let store = store()
        let game = try installHello(store)
        defer { forget(game) }
        UserDefaults.standard.removeObject(forKey: FrameQueuePrefs.key)
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertEqual(session.loop.queueDepth, 2)
        XCTAssertEqual(session.romSHA1, CoreTests.n64HelloGameID)
        XCTAssertFalse(session.aspectApplies, "every frame fills 4:3")
        XCTAssertEqual(session.saveFooter, "no battery save")
        XCTAssertFalse(session.loop.rumbling)
        Thread.sleep(forTimeInterval: 0.5)
        launcher.quit()
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.saveURL.path(percentEncoded: false)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: StarfruitLibrary.pakURL(for: game).path(percentEncoded: false)))
        let auto = StateStore.folder(documents: store.documents, fruit: .starfruit, romSHA1: CoreTests.n64HelloGameID).appending(path: "auto.state")
        XCTAssertTrue(try StateStore.decompress(Data(contentsOf: auto)).starts(with: Data("STFR".utf8)))
    }

    /// A `.mpk` beside the game is in the core before the first frame, whatever the pak choice
    /// (CORE-ABI v1.5: the 32 KiB are addressed whether or not a pak is plugged in).
    func testTheControllerPakIsRestoredAtBoot() throws {
        let store = store()
        let game = try installHello(store)
        defer { forget(game) }
        let mpk = Data((0..<32768).map { UInt8(truncatingIfNeeded: $0 &* 7 &+ 3) })
        for pak in N64Pak.allCases {
            StarfruitLibrary.setPak(pak, for: game)
            try mpk.write(to: StarfruitLibrary.pakURL(for: game))
            let booted = try GameSession.bootStarfruit(game: game, store: store)
            let core = try XCTUnwrap(booted.core as? StarfruitCore)
            XCTAssertEqual(core.readPak(), mpk, pak.title)
            XCTAssertEqual(booted.gameKey, CoreTests.n64HelloGameID)
        }
    }

    func testThePakIsAPerGameChoiceDefaultingToTheControllerPak() throws {
        let store = store()
        let game = try installHello(store)
        defer { forget(game) }
        XCTAssertEqual(StarfruitLibrary.pak(for: game), .controllerPak)
        StarfruitLibrary.setPak(.rumblePak, for: game)
        XCTAssertEqual(StarfruitLibrary.pak(for: game), .rumblePak)
        StarfruitLibrary.setPak(.none, for: game)
        XCTAssertEqual(StarfruitLibrary.pak(for: game), .none)
    }

    /// Remove with saves takes the `.sav` and the `.mpk` too, named before the ROM goes.
    func testRemoveTakesBothSaves() throws {
        let store = store()
        let game = try installHello(store)
        defer { forget(game) }
        let sav = game.saveURL
        let mpk = StarfruitLibrary.pakURL(for: game)
        try Data(count: 512).write(to: sav)
        try Data(count: 32768).write(to: mpk)
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.remove(game, alsoSaves: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sav.path(percentEncoded: false)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: mpk.path(percentEncoded: false)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.url.path(percentEncoded: false)))
    }

    // MARK: Controls

    func testTheOverlayHasTheN64Pad() throws {
        let layout = OverlayLayout.make(fruit: .starfruit, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0))
        let stick = try XCTUnwrap(layout.stick)
        let touch = OverlayTouch(point: CGPoint(x: stick.frame.midX, y: stick.frame.minY - 300), startedOnDpad: false, startedOnStick: true)
        XCTAssertEqual(layout.stickAxes(for: [touch])?.y, -32767, "up is negative Y")
        XCTAssertEqual(layout.mask(for: [touch]), [], "the stick is axes, never buttons")
        let labels = Dictionary(uniqueKeysWithValues: layout.items.compactMap { item -> (String, String)? in
            guard case .button(let bit) = item.control else { return nil }
            return (bit.identifier, item.label)
        })
        // CORE-ABI v1.5: A = bit B, B = bit Y, Z = bit L2, the C buttons bits 17-20.
        XCTAssertEqual(labels["b"], "A")
        XCTAssertEqual(labels["y"], "B")
        XCTAssertEqual(labels["l2"], "Z")
        XCTAssertEqual(labels["l"], "L")
        XCTAssertEqual(labels["r"], "R")
        XCTAssertEqual(labels["start"], "Start")
        XCTAssertEqual(labels["cup"], "\u{25B2}")
        XCTAssertEqual(labels["cdown"], "\u{25BC}")
        XCTAssertEqual(labels["cleft"], "\u{25C0}")
        XCTAssertEqual(labels["cright"], "\u{25B6}")
        XCTAssertNil(labels["select"], "the N64 has no Select")
        XCTAssertEqual(InputMask.cUp.rawValue, 1 << 17)
        XCTAssertEqual(InputMask.cRight.rawValue, 1 << 20)
    }

    /// Landscape on an iPhone 15: everything at most 150 pt in from the symmetric inset, so the
    /// 4:3 picture gets 4x between the controls.
    func testLandscapeLeavesRoomForTheFourByThreePicture() {
        let size = CGSize(width: 852, height: 393)
        let safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (0, 59, 21, 0)
        let layout = OverlayLayout.make(fruit: .starfruit, size: size, safe: safe)
        for item in layout.items {
            let inFromLeft = item.frame.maxX - 59
            let inFromRight = size.width - 59 - item.frame.minX
            XCTAssertLessThanOrEqual(min(inFromLeft, inFromRight), 150, "\(item.label)")
        }
        let clear = layout.clearRegion(in: CGRect(x: 59, y: 0, width: size.width - 118, height: size.height - 21), screenWidth: size.width)
        let fit = PictureLayout.fit(native: (320, 240), in: CGSize(width: clear.width * 3, height: clear.height * 3), mode: .integer)
        XCTAssertGreaterThanOrEqual(fit.scale, 4)
    }

    func testControllerMapping() {
        var p = PadSnapshot()
        p.south = true
        p.west = true
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [.b, .y], "south = A, west = B")
        p = PadSnapshot()
        p.north = true
        p.east = true
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [.cLeft, .cDown])
        p = PadSnapshot()
        p.leftTrigger = true
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [.l2], "a trigger is Z")
        p = PadSnapshot()
        p.rightTrigger = true
        p.leftShoulder = true
        p.rightShoulder = true
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [.l2, .l, .r])
        p = PadSnapshot()
        p.stickX = 1
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [], "the left stick is the stick, not the d-pad")
        p = PadSnapshot()
        p.hasHome = true
        p.options = true
        p.menu = true
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [.start], "with Home: Menu is Start, no Select")
        p = PadSnapshot()
        p.options = true
        XCTAssertEqual(ControllerMapping.mask(p, n64: true), [.start], "without Home: Options is Start")
    }
}
