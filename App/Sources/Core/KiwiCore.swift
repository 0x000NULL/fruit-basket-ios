import FBCore
import Foundation

/// Kiwi (PC Engine / TurboGrafx-16) over `fb_kiwi_*`, CORE-ABI v1.3 (mapped with v1.0 and v1.1
/// calls plus two Kiwi extras).
///
/// 256x240 base at 715909/11921 Hz (~60.05), one port. The frame follows the VCE's dot clock (256,
/// 341 or 512 wide, all spanning the same TV picture) and the game's line count, so `frameSize`
/// is read after every `runFrame`, and the picture is laid out from the base size with 8:7 TV
/// pixels (UI-SPEC §16). The 2 KB backup RAM is the battery save, always present.
///
/// Two host inputs, set at create and kept across reset and state loads: the region (US cards
/// lock out on a PC Engine, so it comes from the file name: `KiwiRegion`) and the Avenue Pad 6
/// (a per-game choice; III-VI are mask bits X, Y, L, R).
final class KiwiCore: FruitCore {
    let fruit = Fruit.kiwi
    let info: CoreInfo
    let display: CoreDisplay
    /// The Avenue Pad 6 is plugged in (Game sheet › Settings… › 6-button pad).
    let sixButton: Bool
    private let handle: OpaquePointer

    /// `us`: a TurboGrafx-16 (the default) or a PC Engine. Both are set before the first frame,
    /// since games read the region while booting.
    init(rom: Data, us: Bool = true, sixButton: Bool = false) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_kiwi_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        self.sixButton = sixButton
        info = CoreInfo(fb_kiwi_info(handle))
        display = CoreDisplay(fb_kiwi_display(handle))
        fb_kiwi_set_region(handle, us)
        fb_kiwi_set_six_button(handle, sixButton)
    }

    deinit {
        fb_kiwi_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_kiwi_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_kiwi_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_kiwi_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_kiwi_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_kiwi_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_kiwi_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_kiwi_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_kiwi_sram_read(handle, out, cap) }
    }

    /// Exactly 2048 bytes (`FB_ERR_SAVE` otherwise).
    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_kiwi_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_kiwi_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_kiwi_state_save(handle, out, len) }, free: fb_kiwi_buffer_free)
    }

    /// Keeps the live backup RAM, the region and the pad (kiwi docs/ffi-v1.3.md).
    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_kiwi_state_load(handle, ptr, len)) }
    }
}

/// Where a HuCard was sold, from its file name (UI-SPEC §16): the image's bytes don't say, and US
/// cards lock out on a PC Engine.
enum KiwiRegion {
    /// Japan when one of the name's parenthesised groups lists "Japan" or "J" and none of it is
    /// USA, U, World or W ("(Japan)", "(J)"); anything else is US ("(USA)", "(Japan, USA)", no
    /// tag). Case-insensitive, items split on commas.
    static func isUS(fileName: String) -> Bool {
        var japan = false
        var rest = Substring(fileName)
        while let open = rest.firstIndex(of: "("), let close = rest[open...].firstIndex(of: ")") {
            let items = rest[rest.index(after: open)..<close]
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            if items.contains(where: { ["usa", "u", "world", "w"].contains($0) }) { return true }
            if items.contains(where: { ["japan", "j"].contains($0) }) { japan = true }
            rest = rest[rest.index(after: close)...]
        }
        return !japan
    }
}
