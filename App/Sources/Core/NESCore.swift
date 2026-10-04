import FBCore
import Foundation

/// Crabapple (NES) over `fb_nes_*`.
final class NESCore: FruitCore {
    let fruit = Fruit.crabapple
    let info: CoreInfo
    private let handle: OpaquePointer

    /// The region (NTSC, PAL, Dendy) comes from the iNES header.
    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_nes_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_nes_info(handle))
    }

    deinit {
        fb_nes_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_nes_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_nes_run_frame(handle))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_nes_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_nes_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_nes_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_nes_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_nes_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_nes_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_nes_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_nes_state_save(handle, out, len) }, free: fb_nes_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_nes_state_load(handle, ptr, len)) }
    }

    // MARK: NES extras

    /// Zapper on port 2. `present == false` plugs the pad back in. `x`/`y` are native pixels
    /// (256x240); nil aims off-screen.
    func setZapper(present: Bool, aim: (x: Int, y: Int)?, trigger: Bool) {
        fb_nes_set_zapper(handle, present, Int32(aim?.x ?? -1), Int32(aim?.y ?? -1), trigger)
    }

    /// One Game Genie / raw code or `+` chain per line; an empty list clears them all.
    /// Returns how many applied and how many were rejected.
    @discardableResult
    func setCheats(_ codes: [String]) -> (applied: Int, rejected: Int) {
        var rejected: UInt32 = 0
        let applied = codes.joined(separator: "\n").withCString { fb_nes_set_cheats(handle, $0, &rejected) }
        return (Int(applied), Int(rejected))
    }
}
