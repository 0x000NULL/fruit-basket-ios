import FBCore
import XCTest
@testable import FruitBasket

/// Both cores through the Swift `FruitCore` layer, on the simulator, against the free ROMs in
/// test-roms/. The golden hashes must equal those in rust/fbcore/tests/golden.rs.
final class CoreTests: XCTestCase {
    static let gbaHelloFrames = 120
    static let gbaHelloHash: UInt64 = 0x62b7_6c0e_0223_a81c
    static let nesAccuracyCoinFrames = 120
    static let nesAccuracyCoinHash: UInt64 = 0x16b5_b204_31f5_1a16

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

    /// CORE-ABI test 3: about 48000 frames of audio per emulated second (±2%).
    func testAudioIs48kPerEmulatedSecond() throws {
        for core in [try GBACore(rom: rom("hello", "gba")) as any FruitCore,
                     try NESCore(rom: rom("AccuracyCoin", "nes"))] {
            let frames = 60
            let buffer = UnsafeMutablePointer<Int16>.allocate(capacity: 1024 * 2)
            defer { buffer.deallocate() }
            var total = 0
            for _ in 0..<frames {
                try core.runFrame()
                while true {
                    let n = core.readAudio(into: buffer, maxFrames: 1024)
                    total += n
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
                     try NESCore(rom: rom("AccuracyCoin", "nes"))] {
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

    func testGarbageROMIsRefused() {
        let garbage = Data(repeating: 0, count: 4096)
        XCTAssertThrowsError(try GBACore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        XCTAssertThrowsError(try NESCore(rom: garbage)) { XCTAssertEqual($0 as? CoreError, .rom) }
        XCTAssertThrowsError(try GBACore(rom: Data())) { XCTAssertNotNil($0 as? CoreError) }
    }

    private func assertOpaque(_ core: any FruitCore, file: StaticString = #filePath, line: UInt = #line) {
        let px = UnsafeBufferPointer(start: core.framebuffer, count: core.framebufferByteCount)
        XCTAssertEqual(px.count, core.info.width * core.info.height * 4, file: file, line: line)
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
