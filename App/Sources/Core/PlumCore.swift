import FBCore
import Foundation

/// Plum (Genesis / Mega Drive) over `fb_plum_*`, CORE-ABI v1.3 (v1.0 and v1.1 calls and the 4:3
/// flag).
///
/// 320x224 base (PAL 240) at 3579545/59736 Hz (~59.92), two ports. The frame is 256 or 320 wide
/// and doubles in interlace, and every frame fills the base's 4:3 rectangle. The pad is a
/// six-face pad by position (C = A east, B = B south, A = Y west, X = L, Y = X north, Z = R,
/// Mode = Select); the core plugs in a 6-button pad when the cart's header lists one, and
/// `sixButton` mirrors that so the overlay shows X, Y, Z and Mode (UI-SPEC §19). The backup
/// memory (battery RAM or EEPROM) is the `.sav`; a state load keeps the live save.
final class PlumCore: FruitCore {
    let fruit = Fruit.plum
    let info: CoreInfo
    let display: CoreDisplay
    /// The header lists a 6-button pad, so the core plugged one into both ports.
    let sixButton: Bool
    private let handle: OpaquePointer

    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_plum_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_plum_info(handle))
        display = CoreDisplay(fb_plum_display(handle))
        sixButton = GenesisHeader.sixButton(rom)
    }

    deinit {
        fb_plum_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_plum_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_plum_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_plum_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_plum_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_plum_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_plum_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_plum_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_plum_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_plum_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_plum_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_plum_state_save(handle, out, len) }, free: fb_plum_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_plum_state_load(handle, ptr, len)) }
    }
}

/// The Genesis header, read app-side the way the core reads it (as Olive reads 0x143).
enum GenesisHeader {
    /// The cart lists a 6-button pad: "6" in the device support field ($190-$19F), as plum's
    /// `Plum::new` decides. An interleaved `.smd` is read through its first block de-interleaved.
    static func sixButton(_ rom: Data) -> Bool {
        let bytes = [UInt8](rom)
        let image = looksInterleaved(bytes) ? firstBlock(bytes) : bytes
        guard image.count >= 0x1A0 else { return false }
        return image[0x190 ..< 0x1A0].contains(UInt8(ascii: "6"))
    }

    /// plum's `looks_interleaved`: a 512-byte copier header with $AA $BB at bytes 8 and 9, then
    /// whole 16 KB blocks.
    static func looksInterleaved(_ data: [UInt8]) -> Bool {
        data.count > 512 && (data.count - 512) % 0x4000 == 0 && data[8] == 0xAA && data[9] == 0xBB
    }

    /// plum's `deinterleave` of the first block only: the first half holds the odd bytes.
    private static func firstBlock(_ data: [UInt8]) -> [UInt8] {
        let half = 0x2000
        var out = [UInt8](repeating: 0, count: 2 * half)
        for i in 0 ..< half {
            out[2 * i + 1] = data[512 + i]
            out[2 * i] = data[512 + half + i]
        }
        return out
    }
}
