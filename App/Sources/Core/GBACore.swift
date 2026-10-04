import FBCore
import Foundation

/// Strawberry (GBA) over `fb_gba_*`.
final class GBACore: FruitCore {
    let fruit = Fruit.strawberry
    let info: CoreInfo
    private let handle: OpaquePointer

    /// Boots with the HLE BIOS (no BIOS file needed).
    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_gba_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_gba_info(handle))
        setClock()
    }

    deinit {
        fb_gba_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_gba_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_gba_run_frame(handle))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_gba_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_gba_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_gba_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_gba_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_gba_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_gba_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_gba_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_gba_state_save(handle, out, len) }, free: fb_gba_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_gba_state_load(handle, ptr, len)) }
        // A state carries the clock it was saved with; the cart should see the real time.
        setClock()
    }

    // MARK: GBA extras

    /// Clock carts read local wall time. Called after init and after every `loadState`.
    func setClock(_ date: Date = Date()) {
        let local = Int64(date.timeIntervalSince1970) + Int64(TimeZone.current.secondsFromGMT(for: date))
        fb_gba_set_rtc(handle, local)
    }

    /// Boktai solar sensor, 0 = dark.
    func setSunLevel(_ level: UInt8) {
        fb_gba_set_sun_level(handle, level)
    }
}
