import FBCore
import XCTest
@testable import FruitBasket

/// Kumquat (PlayStation Portable, CORE-ABI v1.6): the fruit, import routing through the probe,
/// a session on the frame queue, the memory stick and its backup, the nub (UI-SPEC §20).
final class KumquatTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "KumquatTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func bundled(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "pbp"), "\(name).pbp not bundled")
    }

    private func store() -> GameStore {
        GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
    }

    /// Clears what a test's games left in UserDefaults (probe cache, per-game settings).
    private func forget(_ game: Game) {
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    // MARK: The fruit

    func testKumquatIsNumberFourteenOnTheFrameQueue() {
        XCTAssertEqual(Fruit.kumquat.number, 14)
        XCTAssertEqual(Fruit.kumquat.system, "PSP")
        XCTAssertEqual(Fruit.kumquat.consoles, "PSP")
        for ext in ["iso", "CSO", "chd", "pbp", "elf"] {
            XCTAssertEqual(Fruit.forExtension(ext), .kumquat, ext)
        }
        XCTAssertNil(Fruit.forExtension("prx"), "a PRX is a module, not a game")
        XCTAssertEqual(Fruit.kumquat.slotAspect, 480.0 / 272.0, accuracy: 0.0001)
        XCTAssertTrue(Fruit.kumquat.usesFrameQueue)
        XCTAssertEqual(Fruit.allCases.filter(\.usesFrameQueue), [.kumquat, .starfruit], "every other fruit stays lockstep")
    }

    // MARK: Import

    func testAnEbootIsRenamedToItsTitle() throws {
        let store = store()
        let eboot = root.appending(path: "pick/EBOOT.PBP")
        try FileManager.default.createDirectory(at: eboot.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: try bundled("kumquat-hello"), to: eboot)
        let result = store.importFiles([eboot])
        XCTAssertEqual(result.imported, ["Kumquat hello.pbp"])
        let game = try XCTUnwrap(store.games.first { $0.fruit == .kumquat })
        defer { forget(game) }
        XCTAssertEqual(game.title, "Kumquat hello")
        XCTAssertEqual(KumquatLibrary.probe(game)?.gameID, CoreTests.pspHelloGameID)
    }

    func testWhatTheProbeRefusesIsSkippedOrStaysFigs() throws {
        let store = store()
        let pick = root.appending(path: "pick", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: pick, withIntermediateDirectories: true)
        let junk = Data(repeating: 0x5A, count: 64 * 1024)
        for name in ["junk.cso", "junk.chd", "junk.elf", "junk.iso"] { try junk.write(to: pick.appending(path: name)) }
        let result = store.importFiles(["junk.cso", "junk.chd", "junk.elf", "junk.iso"].map { pick.appending(path: $0) })
        XCTAssertTrue(result.skipped.contains("junk.cso: not a PSP game"), "\(result.skipped)")
        XCTAssertTrue(result.skipped.contains("junk.chd: not a PSP disc"), "\(result.skipped)")
        XCTAssertTrue(result.skipped.contains("junk.elf: not a PSP game"), "\(result.skipped)")
        XCTAssertFalse(store.games.contains { $0.fruit == .kumquat })
        // A lone .iso the probe refuses is a PS1 disc: Fig wraps it in its own folder (§14).
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.gamesFolder(.fig).appending(path: "junk/junk.iso").path(percentEncoded: false)))
    }

    func testEbootNames() {
        let probe = KumquatCore.Probe(gameID: "psp-0", title: "A/B: C?", encrypted: false)
        XCTAssertEqual(KumquatLibrary.ebootName(for: URL(fileURLWithPath: "/x/eboot.pbp"), probe: probe), "A B  C.pbp")
        XCTAssertNil(KumquatLibrary.ebootName(for: URL(fileURLWithPath: "/x/game.pbp"), probe: probe), "only EBOOT.PBP is renamed")
        XCTAssertNil(KumquatLibrary.ebootName(for: URL(fileURLWithPath: "/x/EBOOT.PBP"),
                                              probe: KumquatCore.Probe(gameID: "psp-0", title: "", encrypted: false)))
    }

    // MARK: A session

    /// Play on hello: the frame queue at depth 2, the stick made and set, states under the
    /// game_id, and a (zlib-compressed) auto.state on Quit. No .sav.
    func testPlayRunsOnTheQueueWithTheStick() throws {
        let store = store()
        try FileManager.default.copyItem(at: try bundled("kumquat-hello"), to: store.gamesFolder(.kumquat).appending(path: "kumquat-hello.pbp"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .kumquat })
        defer { forget(game) }
        UserDefaults.standard.removeObject(forKey: FrameQueuePrefs.key)
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertEqual(session.loop.queueDepth, 2)
        XCTAssertEqual(session.romSHA1, CoreTests.pspHelloGameID)
        XCTAssertEqual(session.saveFooter, "saves on the memory stick")
        XCTAssertFalse(session.hasBatterySave)
        XCTAssertFalse(session.aspectApplies, "square pixels")
        let stick = KumquatLibrary.stick(documents: store.documents)
        XCTAssertTrue(FileManager.default.fileExists(atPath: stick.appending(path: "PSP/SAVEDATA").path(percentEncoded: false)))
        Thread.sleep(forTimeInterval: 0.5)
        launcher.quit()
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.saveURL.path(percentEncoded: false)))
        let auto = StateStore.folder(documents: store.documents, fruit: .kumquat, romSHA1: CoreTests.pspHelloGameID).appending(path: "auto.state")
        let file = try Data(contentsOf: auto)
        XCTAssertLessThan(file.count, 16 * 1024 * 1024, "far under the raw ~36 MB")
        XCTAssertTrue(try StateStore.decompress(file).starts(with: Data("KMQF".utf8)))
    }

    func testFrameQueueOffRunsLockstep() {
        let defaults = UserDefaults(suiteName: "KumquatTests")!
        defer { defaults.removePersistentDomain(forName: "KumquatTests") }
        XCTAssertEqual(FrameQueuePrefs.depth(for: .kumquat, defaults: defaults), 2)
        defaults.set(false, forKey: FrameQueuePrefs.key)
        XCTAssertEqual(FrameQueuePrefs.depth(for: .kumquat, defaults: defaults), 0)
    }

    func testStatesCarryTheIdentityAndRefuseGarbage() throws {
        let core = try KumquatCore(rom: Data(contentsOf: try bundled("kumquat-hello")))
        for _ in 0..<10 { try core.runFrame() }
        let state = try core.saveState()
        XCTAssertTrue(state.starts(with: Data("KMQF".utf8)))
        XCTAssertNoThrow(try core.loadState(state))
        XCTAssertThrowsError(try core.loadState(Data(repeating: 1, count: 64))) {
            XCTAssertEqual($0 as? CoreError, .state)
        }
        // On disk it's zlib-compressed like every fruit's.
        XCTAssertLessThan(try StateStore.compress(state).count, state.count / 2)
    }

    // MARK: The memory stick

    /// stick.pbp saves through sceUtilitySavedata into the folder; once the write count holds
    /// still for a tick, the backup copies the save.
    func testAGameSavesToTheStickAndTheBackupCopiesIt() throws {
        let stick = root.appending(path: "ms0", directoryHint: .isDirectory)
        let backup = root.appending(path: "ms0-backup", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: stick, withIntermediateDirectories: true)
        let core = try KumquatCore(rom: Data(contentsOf: try bundled("kumquat-stick")))
        try core.setMemstick(stick)
        for _ in 0..<120 { try core.runFrame() }
        XCTAssertEqual(core.memstickWrites, 8)
        let saved = stick.appending(path: "PSP/SAVEDATA/KQST00001SLOT0/PARAM.SFO")
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.path(percentEncoded: false)))

        let copier = StickBackup(stick: stick, backup: backup)
        XCTAssertFalse(copier.tick(writes: core.memstickWrites), "first sight of a new count: wait a tick")
        XCTAssertTrue(copier.tick(writes: core.memstickWrites), "it held still: back up")
        XCTAssertFalse(copier.tick(writes: core.memstickWrites), "nothing new")
        let copy = backup.appending(path: "PSP/SAVEDATA/KQST00001SLOT0/PARAM.SFO")
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: saved))
    }

    func testAMissingStickFolderIsRefused() throws {
        let core = try KumquatCore(rom: Data(contentsOf: try bundled("kumquat-hello")))
        XCTAssertThrowsError(try core.setMemstick(root.appending(path: "nowhere", directoryHint: .isDirectory))) {
            XCTAssertEqual($0 as? CoreError, .argument)
        }
        XCTAssertNoThrow(try core.setMemstick(nil), "no stick inserted")
    }

    // MARK: Controls

    func testTheNubIsAStickWithADeadZone() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        func axes(_ x: CGFloat, _ y: CGFloat) -> [Int16] {
            let a = OverlayLayout.stickAxes(from: frame, to: CGPoint(x: x, y: y))
            return [a.x, a.y]
        }
        XCTAssertEqual(axes(50, 50), [0, 0])
        XCTAssertEqual(axes(54, 52), [0, 0], "inside the 10% dead zone")
        XCTAssertEqual(axes(100, 50), [32767, 0])
        XCTAssertEqual(axes(50, 100), [0, 32767], "Y positive down")
        XCTAssertEqual(axes(-50, 50), [-32767, 0], "clamped to the rim")
    }

    func testATouchThatStartsOnTheNubStaysBoundAndPressesNothing() throws {
        let layout = OverlayLayout.make(fruit: .kumquat, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0))
        let nub = try XCTUnwrap(layout.stick)
        let far = CGPoint(x: nub.frame.maxX + 200, y: nub.frame.midY)
        let touch = OverlayTouch(point: far, startedOnDpad: false, startedOnStick: true)
        XCTAssertEqual(layout.stickAxes(for: [touch])?.x, 32767)
        XCTAssertEqual(layout.mask(for: [touch]), [], "the nub is axes, never buttons")
        XCTAssertNil(layout.stickAxes(for: [OverlayTouch(point: nub.frame.center, startedOnDpad: false)]))
        // The faces by position (UI-SPEC §20).
        let labels = Dictionary(uniqueKeysWithValues: layout.items.compactMap { item -> (String, String)? in
            guard case .button(let bit) = item.control else { return nil }
            return (bit.identifier, item.label)
        })
        XCTAssertEqual(labels["x"], "\u{25B3}")
        XCTAssertEqual(labels["a"], "\u{25CB}")
        XCTAssertEqual(labels["b"], "\u{2715}")
        XCTAssertEqual(labels["y"], "\u{25A1}")
    }

    /// Landscape on an iPhone 15: everything at most 120 pt in from the symmetric inset, so the
    /// 3x picture (480 pt) fits between the controls.
    func testLandscapeLeavesRoomForThreeTimes() {
        let size = CGSize(width: 852, height: 393)
        let safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (0, 59, 21, 0)
        let layout = OverlayLayout.make(fruit: .kumquat, size: size, safe: safe)
        for item in layout.items {
            let inFromLeft = item.frame.maxX - 59
            let inFromRight = size.width - 59 - item.frame.minX
            XCTAssertLessThanOrEqual(min(inFromLeft, inFromRight), 120, "\(item.label)")
        }
        let clear = layout.clearRegion(in: CGRect(x: 59, y: 0, width: size.width - 118, height: size.height - 21), screenWidth: size.width)
        let fit = PictureLayout.fit(native: (480, 272), in: CGSize(width: clear.width * 3, height: clear.height * 3), mode: .integer)
        XCTAssertGreaterThanOrEqual(fit.scale, 3)
    }
}
