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
    // Pear: pear's own golden (docs/ffi-v1.2.md), NDS_HELLO_HASH in golden.rs. The ROM counts
    // frames on the top screen, so the frame count is part of it.
    static let ndsHelloFrames = 60
    static let ndsHelloHash: UInt64 = 0xc3f6_e200_6a48_abcd
    // Fig: fig's own golden (docs/ffi-v1.3.md), PS1_HELLO_HASH in golden.rs. fig-hello.exe and
    // the test disc built from it reach the same frame.
    static let ps1HelloFrames = 60
    static let ps1HelloHash: UInt64 = 0xbe9a_f558_b854_715b
    // Coconut: coconut's own golden (docs/ffi-v1.3.md), A26_HELLO_HASH in golden.rs.
    static let a26HelloFrames = 60
    static let a26HelloHash: UInt64 = 0xcabe_7fa3_0721_95f8
    // Kiwi: kiwi's own golden (docs/ffi-v1.3.md), PCE_HELLO_HASH in golden.rs.
    static let pceHelloFrames = 60
    static let pceHelloHash: UInt64 = 0xd43d_374f_f677_d59d
    // Cherry: cherry's own golden (docs/ffi-v1.3.md), SMS_HELLO_HASH in golden.rs: the 256x224
    // TV picture with border bands.
    static let smsHelloFrames = 60
    static let smsHelloHash: UInt64 = 0x8617_a352_0516_c09d
    // Durian: durian's goldens (docs/ffi-v1.4.md), NEO_HELLO_HASH and NEO_CLONE_HASH in golden.rs.
    static let neoHelloFrames = 60
    static let neoHelloHash: UInt64 = 0xfef1_1178_55f6_38ce
    static let neoCloneHash: UInt64 = 0xb280_1006_ca10_cdde
    // Plum: plum's own golden (docs/ffi-v1.3.md), MD_HELLO_HASH in golden.rs.
    static let mdHelloFrames = 60
    static let mdHelloHash: UInt64 = 0x01aa_248b_2266_abdd
    // Kumquat: kumquat's frozen golden (docs/ffi-v1.6.md), PSP_HELLO_HASH and PSP_HELLO_GAME_ID
    // in golden.rs.
    static let pspHelloFrames = 60
    static let pspHelloHash: UInt64 = 0x4ffb_41d1_7f97_02b5
    static let pspHelloGameID = "psp-06494e2a2f2d5d8a"
    // Starfruit: starfruit's frozen golden (docs/ffi-v1.5.md), N64_HELLO_HASH and
    // N64_HELLO_GAME_ID in golden.rs. 320x237 with the default Expansion Pak.
    static let n64HelloFrames = 60
    static let n64HelloHash: UInt64 = 0xd48b_2152_7211_f159
    static let n64HelloGameID = "n64-2db94bd5470db650"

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
        XCTAssertEqual(fb_pear_abi_version(), 1)
        XCTAssertEqual(fb_pear_abi_minor(), 2, "Pear is a CORE-ABI v1.2 core")
        XCTAssertTrue(Fruit.pear.coreVersion.contains("+"), Fruit.pear.coreVersion)
        XCTAssertEqual(fb_fig_abi_version(), 1)
        XCTAssertEqual(fb_fig_abi_minor(), 3, "Fig is a CORE-ABI v1.3 core")
        XCTAssertTrue(Fruit.fig.coreVersion.contains("+"), Fruit.fig.coreVersion)
        XCTAssertEqual(fb_coconut_abi_version(), 1)
        XCTAssertEqual(fb_coconut_abi_minor(), 3, "Coconut is a CORE-ABI v1.3 core")
        XCTAssertTrue(Fruit.coconut.coreVersion.contains("+"), Fruit.coconut.coreVersion)
        XCTAssertEqual(fb_kiwi_abi_version(), 1)
        XCTAssertEqual(fb_kiwi_abi_minor(), 3, "Kiwi is mapped against CORE-ABI v1.3")
        XCTAssertTrue(Fruit.kiwi.coreVersion.contains("+"), Fruit.kiwi.coreVersion)
        XCTAssertEqual(fb_cherry_abi_version(), 1)
        XCTAssertEqual(fb_cherry_abi_minor(), 3, "Cherry is mapped against CORE-ABI v1.3")
        XCTAssertTrue(Fruit.cherry.coreVersion.contains("+"), Fruit.cherry.coreVersion)
        XCTAssertEqual(fb_durian_abi_version(), 1)
        XCTAssertEqual(fb_durian_abi_minor(), 4, "Durian is a CORE-ABI v1.4 core")
        XCTAssertTrue(Fruit.durian.coreVersion.contains("+"), Fruit.durian.coreVersion)
        XCTAssertEqual(fb_plum_abi_version(), 1)
        XCTAssertEqual(fb_plum_abi_minor(), 3, "Plum is a CORE-ABI v1.3 core")
        XCTAssertTrue(Fruit.plum.coreVersion.contains("+"), Fruit.plum.coreVersion)
        XCTAssertEqual(fb_kumquat_abi_version(), 1)
        XCTAssertEqual(fb_kumquat_abi_minor(), 6, "Kumquat is a CORE-ABI v1.6 core")
        XCTAssertTrue(Fruit.kumquat.coreVersion.contains("+"), Fruit.kumquat.coreVersion)
        XCTAssertEqual(fb_starfruit_abi_version(), 1)
        XCTAssertEqual(fb_starfruit_abi_minor(), 5, "Starfruit is a CORE-ABI v1.5 core")
        XCTAssertTrue(Fruit.starfruit.coreVersion.contains("+"), Fruit.starfruit.coreVersion)
    }

    /// Starfruit: 320x240 base filling 4:3 at 59.94 Hz, four ports, hello keeps no save; the
    /// frame after 60 is 320x237. The game_id is the image's hash (zero CRCs, rule (c)).
    func testN64HelloFramebufferHash() throws {
        let core = try StarfruitCore(rom: rom("starfruit-hello", "z64"))
        XCTAssertEqual(core.info.width, 320)
        XCTAssertEqual(core.info.height, 240)
        XCTAssertEqual(core.info.fpsNum, 2_863_636)
        XCTAssertEqual(core.info.fpsDen, 47_775)
        XCTAssertEqual(core.info.ports, 4)
        XCTAssertTrue(core.display.variableSize)
        XCTAssertTrue(core.display.aspect43)
        XCTAssertEqual(core.sramSize, 0)
        XCTAssertEqual(core.pakSize, 32768)
        XCTAssertFalse(core.rumbling)
        XCTAssertEqual(core.gameID, Self.n64HelloGameID)
        try run(core, frames: Self.n64HelloFrames)
        XCTAssertEqual(core.frameSize.width, 320)
        XCTAssertEqual(core.frameSize.height, 237)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.n64HelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Kumquat: 480x272 at 59.94 Hz, square pixels, one port, no save (the stick holds them);
    /// the game_id is the executable's hash (its PARAM.SFO has pspsdk's default DISC_ID).
    func testPSPHelloFramebufferHash() throws {
        let core = try KumquatCore(rom: rom("kumquat-hello", "pbp"))
        XCTAssertEqual(core.info.width, 480)
        XCTAssertEqual(core.info.height, 272)
        XCTAssertEqual(core.info.fpsNum, 2997)
        XCTAssertEqual(core.info.fpsDen, 50)
        XCTAssertEqual(core.info.ports, 1)
        XCTAssertFalse(core.display.variableSize)
        XCTAssertFalse(core.display.aspect43)
        XCTAssertEqual(core.display.tvParNum, core.display.tvParDen)
        XCTAssertEqual(core.sramSize, 0)
        XCTAssertEqual(core.gameID, Self.pspHelloGameID)
        XCTAssertEqual(core.title, "Kumquat hello")
        try run(core, frames: Self.pspHelloFrames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.pspHelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Kumquat: the core-less probe, through the FbFile read callback, agrees with the core.
    func testPSPProbeReadsTheFileWithoutBooting() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "kumquat-hello", withExtension: "pbp"))
        XCTAssertEqual(KumquatCore.probe(url), KumquatCore.Probe(gameID: Self.pspHelloGameID, title: "Kumquat hello", encrypted: false))
        let gba = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "hello", withExtension: "gba"))
        XCTAssertNil(KumquatCore.probe(gba), "not a PSP game")
    }

    /// Plum: 320x224 filling 4:3, a variable size, two ports, no save on hello.
    func testMDHelloFramebufferHash() throws {
        let core = try PlumCore(rom: rom("plum-hello", "md"))
        XCTAssertEqual(core.info.width, 320)
        XCTAssertEqual(core.info.height, 224)
        XCTAssertEqual(core.info.ports, 2)
        XCTAssertTrue(core.display.variableSize)
        XCTAssertTrue(core.display.aspect43)
        XCTAssertFalse(core.sixButton, "hello's header lists a 3-button pad")
        XCTAssertEqual(core.sramSize, 0)
        try run(core, frames: Self.mdHelloFrames)
        XCTAssertEqual(core.frameSize.width, 320)
        XCTAssertEqual(core.frameSize.height, 224)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.mdHelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Durian: a .neo from memory; 304x224 filling 4:3, two ports, the 67584-byte save.
    func testNeoHelloFramebufferHash() throws {
        let core = try DurianCore(rom: rom("durian-hello", "neo"))
        XCTAssertEqual(core.info.width, 304)
        XCTAssertEqual(core.info.height, 224)
        XCTAssertEqual(core.info.fpsNum, 15_625)
        XCTAssertEqual(core.info.fpsDen, 264)
        XCTAssertEqual(core.info.ports, 2)
        XCTAssertTrue(core.display.aspect43)
        XCTAssertEqual(core.sramSize, 67_584)
        XCTAssertEqual(core.gameID, "neo-0999-eb6fa13e")
        try run(core, frames: Self.neoHelloFrames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.neoHelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Durian: the set and its clone through create_files and the FbFile read callback.
    func testNeoSetsBootThroughTheReadCallback() throws {
        let zip = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "durian-hello", withExtension: "zip"))
        let clone = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "durian-helloc", withExtension: "zip"))
        let set = try DurianCore(files: DurianFiles([zip]), settings: NeoSettings())
        XCTAssertEqual(set.gameID, "durianhello")
        XCTAssertEqual(set.title, "Durian Hello")
        try run(set, frames: Self.neoHelloFrames)
        XCTAssertEqual(hash(set), Self.neoHelloHash, String(format: "got %016llx", hash(set)))
        XCTAssertThrowsError(try DurianCore(files: DurianFiles([clone]), settings: NeoSettings())) {
            XCTAssertEqual($0 as? CoreError, .rom, "a clone alone")
        }
        let withParent = try DurianCore(files: DurianFiles([clone, zip]), settings: NeoSettings())
        XCTAssertEqual(withParent.gameID, "durianhelloc")
        try run(withParent, frames: Self.neoHelloFrames)
        XCTAssertEqual(hash(withParent), Self.neoCloneHash, String(format: "got %016llx", hash(withParent)))
    }

    /// Cherry: a Master System's fixed 256x224 TV picture with 8:7 pixels, two ports, 32 KB of
    /// cart RAM.
    func testSMSHelloFramebufferHash() throws {
        let core = try CherryCore(rom: rom("cherry-hello", "sms"), fileName: "cherry-hello.sms")
        XCTAssertFalse(core.isGameGear)
        XCTAssertEqual(core.info.width, 256)
        XCTAssertEqual(core.info.height, 224)
        XCTAssertEqual(core.info.fpsNum, 3_579_545)
        XCTAssertEqual(core.info.fpsDen, 59_736)
        XCTAssertEqual(core.info.ports, 2)
        XCTAssertEqual(core.display.tvParNum, 8)
        XCTAssertEqual(core.display.tvParDen, 7)
        XCTAssertFalse(core.display.variableSize)
        XCTAssertEqual(core.sramSize, 32_768)
        try run(core, frames: Self.smsHelloFrames)
        XCTAssertEqual(core.frameSize.width, 256)
        XCTAssertEqual(core.frameSize.height, 224)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.smsHelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Kiwi: base 256x240 with 8:7 TV pixels, a frame that follows the dot clock, one port, and
    /// the 2 KB backup RAM.
    func testPCEHelloFramebufferHash() throws {
        let core = try KiwiCore(rom: rom("kiwi-hello", "pce"))
        XCTAssertEqual(core.info.width, 256)
        XCTAssertEqual(core.info.height, 240)
        XCTAssertEqual(core.info.fpsNum, 715_909)
        XCTAssertEqual(core.info.fpsDen, 11_921)
        XCTAssertEqual(core.info.sampleRate, 48_000)
        XCTAssertEqual(core.info.ports, 1)
        XCTAssertEqual(core.display.baseWidth, 256)
        XCTAssertEqual(core.display.baseHeight, 240)
        XCTAssertEqual(core.display.maxWidth, 512)
        XCTAssertEqual(core.display.tvParNum, 8)
        XCTAssertEqual(core.display.tvParDen, 7)
        XCTAssertTrue(core.display.variableSize)
        XCTAssertFalse(core.display.aspect43)
        XCTAssertEqual(core.sramSize, 2048, "the backup RAM")
        try run(core, frames: Self.pceHelloFrames)
        XCTAssertEqual(core.frameSize.width, 256)
        XCTAssertEqual(core.frameSize.height, 240)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.pceHelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Coconut: the television's fixed 160x206 window (NTSC), 4:3, two ports, no saves.
    func testA26HelloFramebufferHash() throws {
        let core = try CoconutCore(rom: rom("coconut-hello", "a26"))
        XCTAssertEqual(core.info.width, 160)
        XCTAssertEqual(core.info.height, 206)
        XCTAssertEqual(core.info.fpsNum, 3_579_545)
        XCTAssertEqual(core.info.fpsDen, 59_736)
        XCTAssertEqual(core.info.sampleRate, 48_000)
        XCTAssertEqual(core.info.ports, 2)
        XCTAssertEqual(core.display.baseWidth, 160)
        XCTAssertEqual(core.display.baseHeight, 206)
        XCTAssertEqual(core.display.tvParNum, 103)
        XCTAssertEqual(core.display.tvParDen, 60)
        XCTAssertFalse(core.display.variableSize)
        XCTAssertTrue(core.display.aspect43)
        XCTAssertEqual(core.sramSize, 0, "a 2600 keeps no saves")
        try run(core, frames: Self.a26HelloFrames)
        XCTAssertEqual(core.frameSize.width, 160)
        XCTAssertEqual(core.frameSize.height, 206)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.a26HelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Fig: a PS-X EXE from memory. NTSC, two ports, a 4:3 display that varies in size, card 1
    /// in from the start, no disc.
    func testPS1HelloExeFramebufferHash() throws {
        let core = try FigCore(rom: rom("fig-hello", "exe"))
        XCTAssertEqual(core.info.width, 320)
        XCTAssertEqual(core.info.height, 240)
        XCTAssertEqual(core.info.fpsNum, 645_120)
        XCTAssertEqual(core.info.fpsDen, 10_783)
        XCTAssertEqual(core.info.sampleRate, 48_000)
        XCTAssertEqual(core.info.ports, 2)
        XCTAssertEqual(core.display.baseWidth, 320)
        XCTAssertEqual(core.display.baseHeight, 240)
        XCTAssertTrue(core.display.variableSize)
        XCTAssertTrue(core.display.aspect43)
        XCTAssertEqual(core.sramSize, 131_072, "memory card 1")
        XCTAssertEqual(core.discID, "")
        try run(core, frames: Self.ps1HelloFrames)
        XCTAssertEqual(core.frameSize.width, 320)
        XCTAssertEqual(core.frameSize.height, 240)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.ps1HelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Fig: the test disc (a cue and two bins) through DiscSet, DiscFiles and the FbFile read
    /// callback, to the same frame as the EXE.
    func testPS1TestDiscBootsThroughTheReadCallback() throws {
        let folder = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "fig-test-disc", withExtension: nil), "fig-test-disc/ not bundled")
        let set = try DiscSet.load(folder: folder).get()
        XCTAssertEqual(set.discs.count, 1)
        XCTAssertEqual(set.discs[0].files.map(\.name),
                       ["fig-test-disc.cue", "fig-test-disc.track1.bin", "fig-test-disc.track2.bin"])
        let core = try FigCore(disc: DiscFiles(set.discs[0]))
        XCTAssertEqual(core.discID, "HELLO.EXE")
        try run(core, frames: Self.ps1HelloFrames)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.ps1HelloHash, String(format: "got %016llx", hash(core)))
    }

    /// Pear: the stacked 256x384 frame of both DS screens, and the v1.2 screens.
    func testNDSHelloFramebufferHash() throws {
        let core = try PearCore(rom: rom("pear-hello", "nds"))
        XCTAssertEqual(core.info.width, 256)
        XCTAssertEqual(core.info.height, 384)
        XCTAssertEqual(core.info.fpsNum, 16_756_991)
        XCTAssertEqual(core.info.fpsDen, 280_095)
        XCTAssertEqual(core.info.sampleRate, 48_000)
        XCTAssertEqual(core.info.ports, 1)
        XCTAssertEqual(core.display, CoreDisplay(fixed: core.info), "fixed size, square pixels")
        XCTAssertEqual(core.screens, [
            CoreScreen(x: 0, y: 0, width: 256, height: 192, touch: false),
            CoreScreen(x: 0, y: 192, width: 256, height: 192, touch: true),
        ])
        XCTAssertEqual(core.sramSize, 0, "a DS header doesn't give the save size")
        try run(core, frames: Self.ndsHelloFrames)
        XCTAssertEqual(core.frameSize.width, 256)
        XCTAssertEqual(core.frameSize.height, 384)
        assertOpaque(core)
        XCTAssertEqual(hash(core), Self.ndsHelloHash, String(format: "got %016llx", hash(core)))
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
    /// warm-up, so a core's boot transient doesn't skew a short window (snes-ffi before v0.2.0
    /// ran ~1.5 frames per run_frame during a big boot DMA, which put a 60-frame window 3% high).
    func testAudioIs48kPerEmulatedSecond() throws {
        for core in [try GBACore(rom: rom("hello", "gba")) as any FruitCore,
                     try NESCore(rom: rom("AccuracyCoin", "nes")),
                     try MulberryCore(rom: rom("hdma-2100-glitch-2ch-0a", "sfc")),
                     try PearCore(rom: rom("pear-hello", "nds")),
                     try FigCore(rom: rom("fig-hello", "exe")),
                     try CoconutCore(rom: rom("coconut-hello", "a26")),
                     try KiwiCore(rom: rom("kiwi-hello", "pce")),
                     try CherryCore(rom: rom("cherry-hello", "sms")),
                     try DurianCore(rom: rom("durian-hello", "neo")),
                     try PlumCore(rom: rom("plum-hello", "md")),
                     try KumquatCore(rom: rom("kumquat-hello", "pbp")),
                     try StarfruitCore(rom: rom("starfruit-hello", "z64"))] {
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
                     try MulberryCore(rom: rom("hdma-2100-glitch-2ch-0a", "sfc")),
                     try PearCore(rom: rom("pear-hello", "nds")),
                     try FigCore(rom: rom("fig-hello", "exe")),
                     try CoconutCore(rom: rom("coconut-hello", "a26")),
                     try KiwiCore(rom: rom("kiwi-hello", "pce")),
                     try CherryCore(rom: rom("cherry-hello", "sms")),
                     try DurianCore(rom: rom("durian-hello", "neo")),
                     try PlumCore(rom: rom("plum-hello", "md")),
                     try KumquatCore(rom: rom("kumquat-hello", "pbp")),
                     try StarfruitCore(rom: rom("starfruit-hello", "z64"))] {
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
        XCTAssertThrowsError(try PearCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        XCTAssertThrowsError(try FigCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // Its reset vector $0000 points outside the cartridge (coconut docs/ffi-v1.3.md).
        XCTAssertThrowsError(try CoconutCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // Not whole 8 KB banks.
        XCTAssertThrowsError(try KiwiCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // Under 8 KB.
        XCTAssertThrowsError(try CherryCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // Not a .neo.
        XCTAssertThrowsError(try DurianCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // No "SEGA" at $100.
        XCTAssertThrowsError(try PlumCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // Neither a PBP nor an ELF.
        XCTAssertThrowsError(try KumquatCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        // No N64 byte-order word (CORE-ABI v1.5 names 4096 zero bytes).
        XCTAssertThrowsError(try StarfruitCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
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
