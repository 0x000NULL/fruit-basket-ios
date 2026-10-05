import FBCore
import XCTest
@testable import FruitBasket

/// Every core through the Swift `FruitCore` layer, on the simulator, against the free ROMs in
/// test-roms/. The golden hashes must equal those in rust/fbcore/tests/golden.rs.
final class CoreTests: XCTestCase {
    static let gbaHelloFrames = 120
    static let gbaHelloHash: UInt64 = 0x62b7_6c0e_0223_a81c
    static let nesAccuracyCoinFrames = 120
    static let nesAccuracyCoinHash: UInt64 = 0x16b5_b204_31f5_1a16
    // Olive: the same values as GB_DMG_ACID2_HASH / GB_CGB_ACID2_HASH in golden.rs.
    static let gbAcid2Frames = 120
    static let gbDmgAcid2Hash: UInt64 = 0x1dac_1c5c_9f6a_5e95
    static let gbCgbAcid2Hash: UInt64 = 0x71a4_a863_fe5b_cde0
    static let snesInidispFrames = 120
    static let snesInidispHash: UInt64 = 0xdea0_5beb_39c0_2aa9

    private func rom(_ name: String, _ ext: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: ext), "\(name).\(ext) not bundled")
        return try Data(contentsOf: url)
    }

    private func run(_ core: any FruitCore, frames: Int) throws {
        for _ in 0..<frames { try core.runFrame() }
    }

    private func hash(_ core: any FruitCore) -> UInt64 {
        fnv1a64(UnsafeBufferPointer(start: core.framebuffer, count: core.framebufferByteCount))
    }

    func testABIVersions() {
        XCTAssertEqual(fb_gba_abi_version(), 1)
        XCTAssertEqual(fb_nes_abi_version(), 1)
        XCTAssertEqual(fbcore_abi_version(), 1)
        XCTAssertTrue(Fruit.strawberry.coreVersion.contains("+"), Fruit.strawberry.coreVersion)
        XCTAssertTrue(Fruit.crabapple.coreVersion.contains("+"), Fruit.crabapple.coreVersion)
        XCTAssertEqual(fb_gb_abi_version(), 1)
        XCTAssertEqual(fb_gb_abi_minor(), 1, "Olive is a CORE-ABI v1.1 core")
        XCTAssertTrue(Fruit.olive.coreVersion.contains("+"), Fruit.olive.coreVersion)
        XCTAssertEqual(fb_snes_abi_version(), 1)
        XCTAssertEqual(fb_snes_abi_minor(), 1)
        XCTAssertTrue(Fruit.mulberry.coreVersion.contains("+"), Fruit.mulberry.coreVersion)
    }

    func testGBAHelloFramebufferHash() throws {
        let core = try GBACore(rom: rom("hello", "gba"))
        XCTAssertEqual(core.info.width, 240)
        XCTAssertEqual(core.info.height, 160)
        XCTAssertEqual(core.info.sampleRate, 48_000)
        try run(core, frames: Self.gbaHelloFrames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.gbaHelloHash, String(format: "got %016llx", hash(core)))
    }

    func testNESAccuracyCoinFramebufferHash() throws {
        let core = try NESCore(rom: rom("AccuracyCoin", "nes"))
        XCTAssertEqual(core.info.width, 256)
        XCTAssertEqual(core.info.height, 240)
        XCTAssertEqual(core.info.ports, 2)
        try run(core, frames: Self.nesAccuracyCoinFrames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.nesAccuracyCoinHash, String(format: "got %016llx", hash(core)))
    }

    /// Mulberry: the INIDISP test's fixed picture, at the base size, packed at 256 wide.
    func testSNESInidispFramebufferHash() throws {
        let core = try MulberryCore(rom: rom("hdma-2100-glitch-2ch-0a", "sfc"))
        XCTAssertEqual(core.info.width, 256)
        XCTAssertEqual(core.info.height, 224)
        XCTAssertEqual(core.info.fpsNum, 39_375_000)
        XCTAssertEqual(core.info.fpsDen, 655_171)
        XCTAssertEqual(core.info.sampleRate, 48_000)
        XCTAssertEqual(core.info.ports, 2)
        XCTAssertEqual(core.display.baseWidth, 256)
        XCTAssertEqual(core.display.baseHeight, 224)
        XCTAssertEqual(core.display.maxWidth, 512)
        XCTAssertEqual(core.display.maxHeight, 478)
        XCTAssertEqual(core.display.tvParNum, 8)
        XCTAssertEqual(core.display.tvParDen, 7)
        XCTAssertTrue(core.display.variableSize)
        XCTAssertEqual(core.cartChip, "")
        try run(core, frames: Self.snesInidispFrames)
        XCTAssertEqual(core.frameSize.width, 256)
        XCTAssertEqual(core.frameSize.height, 224)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.snesInidispHash, String(format: "got %016llx", hash(core)))
    }

    /// CORE-ABI test 3: about 48000 frames of audio per emulated second (±2%), measured after a
    /// warm-up: on the INIDISP ROM Mulberry emits ~1200 frames per frame for its first four
    /// frames after boot (steady state ~799; the burst depends on the ROM), which alone puts a
    /// 60-frame window 3% high.
    func testAudioIs48kPerEmulatedSecond() throws {
        for core in [try GBACore(rom: rom("hello", "gba")) as any FruitCore,
                     try NESCore(rom: rom("AccuracyCoin", "nes")),
                     try MulberryCore(rom: rom("hdma-2100-glitch-2ch-0a", "sfc"))] {
            let warmUp = 10
            let frames = 120
            let buffer = UnsafeMutablePointer<Int16>.allocate(capacity: 1024 * 2)
            defer { buffer.deallocate() }
            var total = 0
            for i in 0..<(warmUp + frames) {
                try core.runFrame()
                while true {
                    let n = core.readAudio(into: buffer, maxFrames: 1024)
                    if i >= warmUp { total += n }
                    if n < 1024 { break }
                }
            }
            let expected = 48_000 * Double(frames) / core.info.fps
            XCTAssertEqual(Double(total), expected, accuracy: expected * 0.02, "\(core.fruit)")
        }
    }

    /// CORE-ABI test 4, through Swift: save, run, hash; load, run, same hash.
    func testStateRoundTrip() throws {
        for core in [try GBACore(rom: rom("hello", "gba")) as any FruitCore,
                     try NESCore(rom: rom("AccuracyCoin", "nes")),
                     try MulberryCore(rom: rom("hdma-2100-glitch-2ch-0a", "sfc"))] {
            try run(core, frames: 60)
            let state = try core.saveState()
            XCTAssertFalse(state.isEmpty)
            try run(core, frames: 60)
            let first = hash(core)
            try core.loadState(state)
            try run(core, frames: 60)
            XCTAssertEqual(hash(core), first, "\(core.fruit)")
        }
    }

    func testForeignStateIsRejected() throws {
        let gba = try GBACore(rom: rom("hello", "gba"))
        let nes = try NESCore(rom: rom("AccuracyCoin", "nes"))
        try run(nes, frames: 1)
        XCTAssertThrowsError(try gba.loadState(nes.saveState())) { XCTAssertEqual($0 as? CoreError, .state) }
        XCTAssertThrowsError(try gba.loadState(Data(repeating: 0xA5, count: 64))) { XCTAssertEqual($0 as? CoreError, .state) }
    }

    func testGBDmgAcid2FramebufferHash() throws {
        let core = try OliveCore(rom: rom("dmg-acid2", "gb"))
        XCTAssertEqual(core.info.width, 160)
        XCTAssertEqual(core.info.height, 144)
        XCTAssertEqual(core.info.fpsNum, 262_144)
        XCTAssertEqual(core.info.fpsDen, 4389)
        XCTAssertEqual(core.info.ports, 1)
        XCTAssertFalse(core.isColor)
        try run(core, frames: Self.gbAcid2Frames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.gbDmgAcid2Hash, String(format: "got %016llx", hash(core)))
    }

    func testGBCgbAcid2FramebufferHash() throws {
        let core = try OliveCore(rom: rom("cgb-acid2", "gbc"))
        XCTAssertTrue(core.isColor)
        try run(core, frames: Self.gbAcid2Frames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.gbCgbAcid2Hash, String(format: "got %016llx", hash(core)))
    }

    /// v1.1 fb_gb_set_dmg_palette: Paper repaints a monochrome game in exactly its four shades.
    func testGBPaletteRepaintsAMonochromeGame() throws {
        let core = try OliveCore(rom: rom("dmg-acid2", "gb"))
        try run(core, frames: Self.gbAcid2Frames)
        let before = hash(core)
        core.setPalette(.paper)
        try core.runFrame()
        XCTAssertNotEqual(hash(core), before)
        let shades = Set(DMGPalette.paper.shades)
        let px = UnsafeBufferPointer(start: core.framebuffer, count: core.framebufferByteCount)
        for i in stride(from: 0, to: px.count, by: 4) {
            let rgb = UInt32(px[i]) << 16 | UInt32(px[i + 1]) << 8 | UInt32(px[i + 2])
            XCTAssertTrue(shades.contains(rgb), String(format: "pixel %06x isn't a Paper shade", rgb))
            if !shades.contains(rgb) { break }
        }
    }

    func testGarbageROMIsRefused() {
        let garbage = Data(repeating: 0, count: 4096)
        XCTAssertThrowsError(try GBACore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        XCTAssertThrowsError(try NESCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        XCTAssertThrowsError(try OliveCore(rom: Data())) { XCTAssertNotNil($0 as? CoreError) }
        XCTAssertThrowsError(try MulberryCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        XCTAssertThrowsError(try GBACore(rom: Data())) { XCTAssertNotNil($0 as? CoreError) }
    }

    private func assertOpaque(_ core: any FruitCore, file: StaticString = #filePath, line: UInt = #line) {
        let px = UnsafeBufferPointer(start: core.framebuffer, count: core.framebufferByteCount)
        XCTAssertEqual(px.count, core.frameSize.width * core.frameSize.height * 4, file: file, line: line)
        XCTAssertTrue(stride(from: 3, to: px.count, by: 4).allSatisfy { px[$0] == 255 }, "alpha", file: file, line: line)
    }
}

/// FNV-1a 64, the same as `fnv1a64` in rust/fbcore/tests/golden.rs.
func fnv1a64(_ bytes: UnsafeBufferPointer<UInt8>) -> UInt64 {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    for b in bytes {
        h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3
    }
    return h
}
