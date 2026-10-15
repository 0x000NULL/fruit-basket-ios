import FBCore
import XCTest
@testable import FruitBasket

/// Fig (PlayStation, CORE-ABI v1.3): the fruit, game folders and their discs (UI-SPEC §14),
/// imports, the 4:3 picture, keys, controls, and a disc game's boot.
final class FigTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "FigTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Writes `files` (relative path → text) under `dir`, making the folders.
    @discardableResult
    private func make(_ dir: URL, _ files: [String: String]) throws -> URL {
        for (path, text) in files {
            let url = dir.appending(path: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        return dir
    }

    private func folder(_ name: String) -> URL {
        root.appending(path: name, directoryHint: .isDirectory)
    }

    private func cue(_ files: String...) -> String {
        files.map { "FILE \"\($0)\" BINARY\r\n  TRACK 01 MODE2/2352\r\n    INDEX 01 00:00:00\r\n" }.joined()
    }

    // MARK: The fruit

    func testFigIsNumberFourAndSavesCardOneAsMcd() {
        XCTAssertEqual(Fruit.forExtension("exe"), .fig)
        XCTAssertEqual(Fruit.fig.number, 4)
        XCTAssertEqual(Fruit.fig.system, "PS1")
        XCTAssertEqual(Fruit.fig.name, "Fig")
        XCTAssertEqual(Fruit.fig.slotAspect, 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertFalse(GrowingFruit.all.contains { $0.name == "Fig" }, "Fig is in the app, not still growing")
        XCTAssertNil(Fruit.forExtension("cue"), "disc images are routed by the importer, not by extension")

        let game = Game(fruit: .fig, url: URL(filePath: "/x/Fig/games/Quest 1.0", directoryHint: .isDirectory))
        XCTAssertTrue(game.isFolder)
        XCTAssertEqual(game.title, "Quest 1.0", "a folder's whole name, dots and all")
        XCTAssertEqual(game.saveURL.path(percentEncoded: false), "/x/Fig/games/Quest 1.0.mcd", "card 1 sits beside the folder")
        let exe = Game(fruit: .fig, url: URL(filePath: "/x/Fig/games/hello.exe"))
        XCTAssertFalse(exe.isFolder)
        XCTAssertEqual(exe.saveURL.lastPathComponent, "hello.mcd")
    }

    // MARK: Cue sheets

    func testCueSheetNamesItsFiles() {
        let text = """
        REM a comment
        FILE "Quest (Track 1).bin" BINARY
          TRACK 01 MODE2/2352
        file Track2.bin BINARY
          TRACK 02 AUDIO
        FILE "sub\\dir/Quest (Track 3).bin" BINARY
        """
        XCTAssertEqual(CueSheet.fileNames(text), ["Quest (Track 1).bin", "Track2.bin", "Quest (Track 3).bin"])
        XCTAssertEqual(CueSheet.fileNames("TRACK 01 AUDIO"), [])
    }

    // MARK: Disc sets

    func testOneFolderCueWithItsBins() throws {
        let dir = try make(folder("Quest"), ["Quest.cue": cue("Quest (Track 1).bin", "quest (track 2).BIN"),
                                             "Quest (Track 1).bin": "1", "Quest (Track 2).bin": "2", "notes.txt": "x"])
        let set = try DiscSet.load(folder: dir).get()
        XCTAssertEqual(set.discs.count, 1)
        XCTAssertEqual(set.discs[0].label, "Quest")
        XCTAssertEqual(set.discs[0].files.map(\.name), ["Quest.cue", "Quest (Track 1).bin", "quest (track 2).BIN"],
                       "the cue's spelling is what the core is told")
        XCTAssertEqual(set.discs[0].files[2].url.lastPathComponent, "Quest (Track 2).bin", "matched without case")
    }

    func testACueMissingAFileIsNoGame() throws {
        let dir = try make(folder("Quest"), ["Quest.cue": cue("Quest (Track 1).bin", "Quest (Track 2).bin"),
                                             "Quest (Track 1).bin": "1"])
        XCTAssertEqual(DiscSet.load(folder: dir), .failure(.missing("Quest (Track 2).bin", cue: "Quest.cue")))
        XCTAssertEqual(DiscError.missing("Quest (Track 2).bin", cue: "Quest.cue").description, "Quest.cue: missing Quest (Track 2).bin")
    }

    func testALoneImageAndTwoImagesWithoutACue() throws {
        let lone = try make(folder("Solo"), ["Solo.iso": "x"])
        XCTAssertEqual(try DiscSet.load(folder: lone).get().discs[0].files.map(\.name), ["Solo.iso"])
        let two = try make(folder("Pair"), ["a.bin": "x", "b.bin": "y"])
        XCTAssertEqual(DiscSet.load(folder: two), .failure(.ambiguous("Pair")))
        let empty = try make(folder("Empty"), ["readme.txt": "x"])
        XCTAssertEqual(DiscSet.load(folder: empty), .failure(.noDisc))
    }

    func testDiscFoldersSortByNumber() throws {
        let dir = try make(folder("Saga"), [
            "Disc 10/s10.iso": "x", "Disc 2/s2.cue": cue("s2.bin"), "Disc 2/s2.bin": "x", "disc1/s1.iso": "x",
        ])
        let set = try DiscSet.load(folder: dir).get()
        XCTAssertEqual(set.discs.map(\.label), ["disc1", "Disc 2", "Disc 10"])
        XCTAssertEqual(DiscSet.discNumber("Saga (Disc 3)"), 3)
        XCTAssertNil(DiscSet.discNumber("Discworld"))
    }

    func testAPlaylistWinsOverDiscFolders() throws {
        let dir = try make(folder("Saga"), [
            "Saga.m3u": "# order\r\nB/two.cue\r\nA\\one.iso\r\n",
            "A/one.iso": "x", "B/two.cue": cue("two.bin"), "B/two.bin": "x", "Disc 1/other.iso": "x",
        ])
        let set = try DiscSet.load(folder: dir).get()
        XCTAssertEqual(set.discs.map(\.label), ["two", "one"])
        let broken = try make(folder("Broken"), ["Broken.m3u": "gone.cue\n"])
        XCTAssertEqual(DiscSet.load(folder: broken), .failure(.missing("gone.cue", cue: nil)))
    }

    // MARK: Import

    func testImportGroupsACueWithItsBinsAndSkipsAnIncompleteOne() throws {
        let store = GameStore(documents: folder("docs"))
        let src = try make(folder("src"), [
            "Quest.cue": cue("Quest (Track 1).bin", "Quest (Track 2).bin"),
            "Quest (Track 1).bin": "1", "Quest (Track 2).bin": "2",
            "Half.cue": cue("Half (Track 1).bin", "Half (Track 2).bin"), "Half (Track 1).bin": "1",
            "Solo.iso": "x", "hello.exe": "x",
        ])
        let picked = ["Quest.cue", "Quest (Track 1).bin", "Quest (Track 2).bin", "Half.cue", "Half (Track 1).bin", "Solo.iso", "hello.exe"]
            .map { src.appending(path: $0) }
        let result = store.importFiles(picked)
        XCTAssertEqual(Set(result.imported), ["Quest", "Solo", "hello.exe"])
        XCTAssertEqual(result.skipped, ["Half.cue: missing Half (Track 2).bin"])
        let games = store.games.filter { $0.fruit == .fig }
        XCTAssertEqual(games.map(\.title), ["hello", "Quest", "Solo"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.gamesFolder(.fig).appending(path: "Half").path(percentEncoded: false)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: src.appending(path: "Solo.iso").path(percentEncoded: false)),
                      "a file from outside the app is copied, not moved")
    }

    func testImportCopiesAPickedFolderWhole() throws {
        let store = GameStore(documents: folder("docs"))
        let saga = try make(folder("src/Saga"), ["Disc 1/a.iso": "x", "Disc 2/b.iso": "y"])
        let result = store.importFiles([saga])
        XCTAssertEqual(result.imported, ["Saga"])
        let game = try XCTUnwrap(store.games.first { $0.fruit == .fig })
        XCTAssertEqual(try DiscSet.load(folder: game.url).get().discs.count, 2)
    }

    func testRescanListsOnlyPlayableFolders() throws {
        let store = GameStore(documents: folder("docs"))
        let games = store.gamesFolder(.fig)
        try make(games, ["Good/Good.iso": "x", "Bad/Bad.cue": cue("Bad.bin"), "loose.bin": "x"])
        store.rescan()
        XCTAssertEqual(store.games.filter { $0.fruit == .fig }.map(\.title), ["Good"])
    }

    // MARK: The picture

    private func display(baseHeight: UInt32) -> CoreDisplay {
        CoreDisplay(FbDisplay(base_width: 320, base_height: baseHeight, max_width: 640, max_height: 512,
                              tv_par_num: 1, tv_par_den: 1, flags: FB_DISPLAY_VARIABLE_SIZE.rawValue | UInt32(FB_DISPLAY_ASPECT_4_3)))
    }

    /// Every frame, 256 or 640 wide, interlaced or not, lays out as the base size stretched to
    /// 4:3: NTSC 320x240 is already 4:3, PAL 320x288 stretches by 1.2.
    func testEveryFrameSizeIsTheSame43Picture() {
        let ntsc = display(baseHeight: 240)
        XCTAssertTrue(ntsc.aspect43)
        for (w, h) in [(256, 240), (320, 240), (640, 480), (368, 240)] {
            let p = ntsc.picture(frameWidth: w, frameHeight: h, par: 1)
            XCTAssertEqual(p.native.width, 320)
            XCTAssertEqual(p.native.height, 240)
            XCTAssertEqual(p.par, 1, accuracy: 0.0001)
        }
        let pal = display(baseHeight: 288).picture(frameWidth: 640, frameHeight: 512, par: 1)
        XCTAssertEqual(pal.native.height, 288)
        XCTAssertEqual(pal.par, 1.2, accuracy: 0.0001)
        XCTAssertEqual(Double(pal.native.width) * pal.par / Double(pal.native.height), 4.0 / 3.0, accuracy: 0.0001)
    }

    /// Portrait on an iPhone 15 (@3x): integer scale on the base height, 3x, a 4:3 rectangle.
    func testPortraitIsAnIntegerScaled43Rectangle() {
        let overlay = OverlayLayout.make(fruit: .fig, size: CGSize(width: 393, height: 852), safe: (59, 0, 34, 0))
        let regionHeight = 852 - 34 - overlay.reservedBottom - (59 + 44)
        let p = display(baseHeight: 240).picture(frameWidth: 640, frameHeight: 480, par: 1)
        let fit = PictureLayout.fit(native: p.native, par: p.par, in: CGSize(width: 393 * 3, height: regionHeight * 3), mode: .integer)
        XCTAssertEqual(fit.scale, 3)
        XCTAssertEqual(fit.rect.height, 720)
        XCTAssertEqual(fit.rect.width / fit.rect.height, 4.0 / 3.0, accuracy: 0.001)
    }

    // MARK: Keys

    func testStateKeysComeFromTheDiscID() {
        XCTAssertEqual(FigLibrary.statesKey("SCUS_941.63"), "SCUS_941.63")
        XCTAssertEqual(FigLibrary.statesKey("A/B C"), "A_B_C")
        let game = Game(fruit: .fig, url: URL(filePath: "/x/Fig/games/Quest", directoryHint: .isDirectory))
        XCTAssertEqual(FigLibrary.discKey("SLUS_123.45", game: game, disc: 1), "SLUS_123.45")
        XCTAssertEqual(FigLibrary.discKey("", game: game, disc: 1), "Quest.disc2", "a disc without SYSTEM.CNF")
    }

    // MARK: Controls

    func testOverlayHasTheSecondShouldersAndAnalog() {
        for (size, safe) in [(CGSize(width: 393, height: 852), (top: CGFloat(59), leading: CGFloat(0), bottom: CGFloat(34), trailing: CGFloat(0))),
                             (CGSize(width: 852, height: 393), (top: 0, leading: 59, bottom: 21, trailing: 0))] {
            let layout = OverlayLayout.make(fruit: .fig, size: size, safe: safe)
            let buttons = layout.items.compactMap { item -> InputMask? in
                if case .button(let bit) = item.control { return bit }
                return nil
            }
            for bit in [InputMask.l, .r, .l2, .r2, .a, .b, .x, .y, .select, .start, .analog] {
                XCTAssertTrue(buttons.contains(bit), "\(bit.identifier) missing at \(size)")
            }
            let analog = try? XCTUnwrap(layout.items.first { $0.control == .button(.analog) })
            if let analog {
                XCTAssertEqual(layout.mask(for: [OverlayTouch(point: analog.frame.center, startedOnDpad: false)]), .analog)
            }
            XCTAssertEqual(layout.items.first { $0.control == .button(.b) }?.label, "\u{2715}", "Cross is south")
        }
        XCTAssertEqual(InputMask.l2.identifier, "l2")
        XCTAssertEqual(InputMask.analog.identifier, "analog")
    }

    func testControllerSticksAreSticksForPS1() {
        var pad = PadSnapshot()
        pad.stickX = 1
        pad.stickY = 1 // up, in GameController's terms
        pad.rightStickX = -1
        pad.leftTrigger = true
        pad.rightTrigger = true
        pad.leftStickClick = true
        pad.rightStickClick = true
        let ps1 = ControllerMapping.mask(pad, ps1: true)
        XCTAssertTrue(ps1.isDisjoint(with: [.up, .down, .left, .right]), "the stick doesn't press the d-pad")
        XCTAssertTrue(ps1.isSuperset(of: [.l2, .r2, .l3, .r3]))
        XCTAssertFalse(ps1.contains(.select))
        XCTAssertEqual(ControllerMapping.axes(pad), [32767, -32767, -32767, 0], "Y positive down")

        // A pad with Home: Options is Select and Menu is Start (Home pauses).
        var home = PadSnapshot()
        home.hasHome = true
        home.options = true
        XCTAssertEqual(ControllerMapping.mask(home, ps1: true), .select)
        home.options = false
        home.menu = true
        XCTAssertEqual(ControllerMapping.mask(home, ps1: true), .start)
        // Without Home, Options stays Start (Menu pauses) and Select is on screen only.
        var plain = PadSnapshot()
        plain.options = true
        XCTAssertEqual(ControllerMapping.mask(plain, ps1: true), .start)
        XCTAssertEqual(ControllerMapping.mask(home, ps1: false), [], "Menu is never a button outside PS1")

        let other = ControllerMapping.mask(pad)
        XCTAssertTrue(other.isSuperset(of: [.right, .up, .select]), "other fruits keep the stick as a d-pad and L3 as Select")
        XCTAssertTrue(other.isDisjoint(with: [.l2, .r2, .l3, .r3]))
    }

    // MARK: Boot

    /// What the Game sheet's Play does, on the seeded test disc: a session starts and nothing
    /// fails (the tour's Play once opened no play screen).
    func testPlayStartsASessionForTheTestDisc() throws {
        let store = GameStore(documents: folder("docs"))
        let bundled = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fig-test-disc", withExtension: nil))
        try FileManager.default.copyItem(at: bundled, to: store.gamesFolder(.fig).appending(path: "fig-test-disc"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .fig })
        XCTAssertTrue(game.isFolder, "\(game.url)")
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: folder("index")))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertEqual(session.romSHA1, "HELLO.EXE")
        XCTAssertFalse(session.isMultiDisc)
        launcher.quit()
    }

    /// An `auto.state` from an older fig-ffi (0.6.0 shipped STATE_VERSION 1; v0.2.0 and v1.0.0
    /// are 2, v1.0.1 is 3, so 0.7.0's and 0.8.0's states are refused too) is
    /// refused: the boot discards it, cold-boots the disc and keeps memory card 1. Old slot
    /// states are refused the same way, and the session reports that, not a crash.
    func testAnOlderStateVersionFallsBackToAColdBootWithTheCard() throws {
        let store = GameStore(documents: folder("docs"))
        let bundled = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fig-test-disc", withExtension: nil))
        try FileManager.default.copyItem(at: bundled, to: store.gamesFolder(.fig).appending(path: "fig-test-disc"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .fig })
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }

        // A real state from this disc, relabelled as version 1 (bytes 4-7, after the magic "FIG" and a NUL).
        let disc = try DiscSet.load(folder: game.url).get().discs[0]
        let core = try FigCore(disc: DiscFiles(disc))
        for _ in 0..<10 { try core.runFrame() }
        var old = try core.saveState()
        XCTAssertEqual(Array(old.prefix(4)), Array("FIG\0".utf8))
        old.replaceSubrange(4..<8, with: [1, 0, 0, 0])
        XCTAssertThrowsError(try core.loadState(old)) { XCTAssertEqual($0 as? CoreError, .state) }

        let states = StateStore(documents: store.documents, fruit: .fig, romSHA1: "HELLO.EXE")
        try states.writeAuto(old)
        let card = Data((0..<131_072).map { UInt8(truncatingIfNeeded: $0 &* 29) })
        try store.writeSave(card, for: game)

        let booted = try GameSession.bootDisc(game: game, store: store)
        XCTAssertFalse(booted.resumed, "the old state isn't used")
        XCTAssertNil(states.readAuto(), "and it's discarded")
        XCTAssertEqual(booted.core.readSRAM(), card, "card 1 survives")
        XCTAssertNoThrow(try booted.core.runFrame())
    }

    /// A disc game boots its current disc, keys the game on disc 1's id, restores card 1 from
    /// `<Title>.mcd`, and keeps its states under the disc's id.
    func testDiscGameBootsWithItsCardAndKeys() throws {
        let store = GameStore(documents: folder("docs"))
        let bundled = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fig-test-disc", withExtension: nil))
        let dest = store.gamesFolder(.fig).appending(path: "fig-test-disc", directoryHint: .isDirectory)
        try FileManager.default.copyItem(at: bundled, to: dest)
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .fig })
        XCTAssertEqual(game.url, dest)
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }

        let card = Data((0..<131_072).map { UInt8(truncatingIfNeeded: $0 &* 13) })
        try store.writeSave(card, for: game)
        let booted = try GameSession.bootDisc(game: game, store: store)
        XCTAssertFalse(booted.resumed)
        XCTAssertEqual(booted.disc, 0)
        XCTAssertEqual(booted.gameKey, "HELLO.EXE")
        XCTAssertEqual(FigLibrary.discID(game, disc: 0), "HELLO.EXE")
        XCTAssertEqual(booted.core.readSRAM(), card, "card 1 from the .mcd")
        XCTAssertEqual(booted.states.folder.lastPathComponent, "HELLO.EXE")
        XCTAssertEqual(FigLibrary.statesKey(for: game, record: LibraryRecord()), "HELLO.EXE")
    }
}
