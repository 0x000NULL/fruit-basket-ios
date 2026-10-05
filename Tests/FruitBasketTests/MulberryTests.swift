import FBCore
import XCTest
@testable import FruitBasket

/// Mulberry (SNES): variable frame size through the Swift layer, base-size layout, the 4:3 TV
/// aspect, .srm saves, X/Y, and the cartridge line.
final class MulberryTests: XCTestCase {
    // MARK: Frame size

    /// The same tiny LoROM as rust/fbcore/tests/snes_frame_size.rs: display on, then BG mode 5
    /// (512 wide), then interlace (448 lines), then mode 0 again (256 wide, still interlaced).
    static func frameSizeROM(stage: UInt8 = 10) -> Data {
        var code: [UInt8] = [0x78] // SEI
        func ppu(_ reg: UInt8, _ value: UInt8) { code += [0xA9, value, 0x8D, reg, 0x21] } // LDA #v; STA $21rr
        func wait(_ n: UInt8) {
            // LDX #n; loop: LDA $4212; BPL loop; LDA $4212; BMI -5; DEX; BNE loop
            code += [0xA2, n, 0xAD, 0x12, 0x42, 0x10, 0xFB, 0xAD, 0x12, 0x42, 0x30, 0xFB, 0xCA, 0xD0, 0xF3]
        }
        ppu(0x00, 0x0F); wait(stage)
        ppu(0x05, 0x05); wait(stage)
        ppu(0x33, 0x01); wait(stage)
        ppu(0x05, 0x00)
        code += [0x80, 0xFE] // BRA *

        var rom = [UInt8](repeating: 0, count: 0x8000)
        rom.replaceSubrange(0..<code.count, with: code)
        rom.replaceSubrange(0x7FC0..<0x7FD5, with: Array("FBCORE FRAME SIZE    ".utf8))
        rom[0x7FD5] = 0x20 // LoROM
        rom[0x7FD7] = 0x05 // 32 KB
        rom[0x7FD9] = 0x01 // NTSC
        rom[0x7FFC] = 0x00 // RESET = $8000
        rom[0x7FFD] = 0x80
        rom.replaceSubrange(0x7FDC..<0x7FE0, with: [0xFF, 0xFF, 0x00, 0x00])
        let sum = rom.reduce(UInt16(0)) { $0 &+ UInt16($1) }
        rom.replaceSubrange(0x7FDC..<0x7FE0, with: [UInt8(~sum & 0xFF), UInt8(~sum >> 8), UInt8(sum & 0xFF), UInt8(sum >> 8)])
        return Data(rom)
    }

    func testFrameSizeFollowsHiresAndInterlaceThroughTheFrameStore() throws {
        let core = try MulberryCore(rom: Self.frameSizeROM())
        let store = FrameStore()
        let buffer = core.framebuffer
        var sizes: [String] = []
        for _ in 0..<50 {
            try core.runFrame()
            XCTAssertEqual(core.framebuffer, buffer, "the framebuffer pointer is stable")
            core.publishFrame(to: store)
            var seen = (0, 0)
            _ = store.read(since: 0) { _, w, h in seen = (w, h) }
            XCTAssertEqual(seen.0, core.frameSize.width)
            XCTAssertEqual(seen.1, core.frameSize.height)
            XCTAssertEqual(core.framebufferByteCount, seen.0 * seen.1 * 4)
            let size = "\(seen.0)x\(seen.1)"
            if sizes.last != size { sizes.append(size) }
        }
        XCTAssertEqual(sizes, ["256x224", "512x224", "512x448", "256x448"])
    }

    // MARK: Layout from the base size

    private let snes = CoreDisplay(fixed: CoreInfo(FbInfo(width: 256, height: 224, fps_num: 39_375_000, fps_den: 655_171, sample_rate: 48_000, ports: 2)))
    private var snesVariable: CoreDisplay {
        var d = snes
        d.maxWidth = 512
        d.maxHeight = 478
        d.tvParNum = 8
        d.tvParDen = 7
        d.variableSize = true
        return d
    }

    func testHiresAndInterlacedFramesLandInTheBaseRectangle() {
        let d = snesVariable
        for (w, h, lw, lh) in [(256, 224, 256, 224), (512, 224, 256, 224), (512, 448, 256, 224),
                               (256, 448, 256, 224), (256, 239, 256, 239), (512, 478, 256, 239)] {
            let l = d.logicalSize(frameWidth: w, frameHeight: h)
            XCTAssertEqual(l.width, lw, "\(w)x\(h)")
            XCTAssertEqual(l.height, lh, "\(w)x\(h)")
        }
        // Same rectangle for every SNES frame shape.
        let drawable = CGSize(width: 1179, height: 987)
        let base = PictureLayout.fit(native: d.logicalSize(frameWidth: 256, frameHeight: 224), in: drawable, mode: .integer)
        let hires = PictureLayout.fit(native: d.logicalSize(frameWidth: 512, frameHeight: 448), in: drawable, mode: .integer)
        XCTAssertEqual(base, hires)
    }

    func testFixedDisplaysAreUntouched() {
        let gba = CoreDisplay(fixed: CoreInfo(FbInfo(width: 240, height: 160, fps_num: 1, fps_den: 1, sample_rate: 48_000, ports: 1)))
        XCTAssertFalse(gba.variableSize)
        XCTAssertEqual(gba.logicalSize(frameWidth: 240, frameHeight: 160).width, 240)
        XCTAssertEqual(gba.logicalSize(frameWidth: 240, frameHeight: 160).height, 160)
        XCTAssertEqual(gba.tvPar, 1)
    }

    /// iPhone 15 portrait region for Mulberry (393 pt wide, 329 pt between the top bar and the
    /// controls, @3x): 4x either way. 4:3 TV is 8/7 wider: 1170 x 896 px.
    func testTVAspectStretchesTheWidthAndKeepsAWholeScale() {
        let d = snesVariable
        let drawable = CGSize(width: 1179, height: 987)
        let square = PictureLayout.fit(native: (256, 224), par: PixelAspect.square.par(for: d), in: drawable, mode: .integer)
        XCTAssertEqual(square.scale, 4)
        XCTAssertEqual(square.rect.size, CGSize(width: 1024, height: 896))
        let tv = PictureLayout.fit(native: (256, 224), par: PixelAspect.tv.par(for: d), in: drawable, mode: .integer)
        XCTAssertEqual(tv.scale, 4)
        XCTAssertEqual(tv.rect.size, CGSize(width: 1170, height: 896))
        XCTAssertEqual(tv.rect.minX, ((1179 - 1170) / 2.0).rounded(.down))
        // Fill keeps the TV shape too: 256 x 8/7 by 224 is 64:49 (~1.306). "4:3" is the nominal
        // TV shape; the 224 visible lines are less than the full raster, so it's not exact.
        let fill = PictureLayout.fit(native: (256, 224), par: 8.0 / 7.0, in: CGSize(width: 1179, height: 2000), mode: .fill)
        XCTAssertEqual(fill.rect.width / fill.rect.height, 64.0 / 49.0, accuracy: 0.005)
    }

    func testAspectDefaultsToSquareAndPersists() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "MulberryTests-\(UUID().uuidString)"))
        XCTAssertEqual(PixelAspect.current(defaults: defaults), .square)
        defaults.set(PixelAspect.tv.rawValue, forKey: PixelAspect.defaultsKey)
        XCTAssertEqual(PixelAspect.current(defaults: defaults), .tv)
    }

    // MARK: Files, input, cartridge line

    func testSFCAndSMCAreMulberryAndSaveAsSRM() {
        XCTAssertEqual(Fruit.forExtension("sfc"), .mulberry)
        XCTAssertEqual(Fruit.forExtension("SMC"), .mulberry)
        XCTAssertEqual(Fruit.mulberry.number, 8)
        XCTAssertEqual(Fruit.mulberry.system, "SNES")
        let game = Game(fruit: .mulberry, url: URL(filePath: "/x/Mulberry/games/Quest.sfc"))
        XCTAssertEqual(game.saveURL.lastPathComponent, "Quest.srm")
        let gba = Game(fruit: .strawberry, url: URL(filePath: "/x/Strawberry/games/Quest.gba"))
        XCTAssertEqual(gba.saveURL.lastPathComponent, "Quest.sav")
        XCTAssertEqual(Fruit.mulberry.slotAspect, 8.0 / 7.0, accuracy: 0.0001)
    }

    func testZippedSFCImportsToMulberry() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "MulberryTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = GameStore(documents: root.appending(path: "Documents"))
        let rom = Self.frameSizeROM()
        let zip = root.appending(path: "pack.zip")
        try TestZip.make([.init(name: "readme.txt", data: Data("x".utf8)), .init(name: "SNES/Quest.smc", data: rom, deflate: true)]).write(to: zip)
        XCTAssertEqual(store.importFiles([zip]).imported, ["Quest.smc"])
        let game = try XCTUnwrap(store.games.first)
        XCTAssertEqual(game.fruit, .mulberry)
        XCTAssertEqual(game.relativePath, "Mulberry/games/Quest.smc")
    }

    func testFaceButtonsByPositionIncludingXAndY() {
        var p = PadSnapshot()
        p.north = true
        XCTAssertEqual(ControllerMapping.mask(p), .x, "north is X, as on a Super Nintendo pad")
        p = PadSnapshot()
        p.west = true
        XCTAssertEqual(ControllerMapping.mask(p), .y, "west is Y")
        XCTAssertEqual(InputMask.x.rawValue, 1 << 10)
        XCTAssertEqual(InputMask.y.rawValue, 1 << 11)
    }

    func testCartridgeLine() {
        XCTAssertEqual(GameSession.cartridgeLine(chip: "SuperFX", batterySave: true), "SuperFX · battery save")
        XCTAssertEqual(GameSession.cartridgeLine(chip: "DSP-1", batterySave: false), "DSP-1")
        XCTAssertEqual(GameSession.cartridgeLine(chip: "", batterySave: true), "battery save")
        XCTAssertEqual(GameSession.cartridgeLine(chip: "", batterySave: false), "no battery save")
    }
}
