import FBCore
import Foundation

/// Durian (Neo Geo MVS / AES) over `fb_durian_*`, CORE-ABI v1.4.
///
/// A game is a MAME-style zip set (and for a clone its parent's zip), read through FbFile
/// callbacks during `create_files` only (`DurianFiles`), or a `.neo` in memory. The picture is a
/// fixed 304x224 that fills 4:3; two ports. The save is always 67584 bytes (the memory card, then
/// the MVS's backup RAM) and keyed on `gameID`, the canonical set name, so it's the desktop's
/// `<set>.sav`. A state never rolls the card back. The machine, region and cabinet are power-on
/// settings, applied at create (UI-SPEC §18); the MVS calendar follows the device's clock.
final class DurianCore: FruitCore {
    let fruit = Fruit.durian
    let info: CoreInfo
    let display: CoreDisplay
    /// "mslug", or "neo-0999-eb6fa13e" for a `.neo` or an unknown set: what saves and states key on.
    let gameID: String
    /// The set database's title ("Metal Slug - Super Vehicle-001"), or the .neo header's name.
    let title: String
    private let handle: OpaquePointer

    /// A `.neo` in memory, with the default settings (MVS, USA).
    convenience init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_durian_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        try self.init(handle: handle, settings: NeoSettings())
    }

    /// A game's files: `files[0]` the game (a zip set or a `.neo`), the rest parent candidates.
    /// Nothing is read after this returns.
    convenience init(files: DurianFiles, settings: NeoSettings) throws {
        var status = FB_OK
        let handle = files.withFbFiles { list, count in fb_durian_create_files(list, count, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        try self.init(handle: handle, settings: settings)
    }

    private init(handle: OpaquePointer, settings: NeoSettings) throws {
        self.handle = handle
        info = CoreInfo(fb_durian_info(handle))
        display = CoreDisplay(fb_durian_display(handle))
        gameID = Self.string { fb_durian_game_id(handle, $0, $1) }
        title = Self.string { fb_durian_title(handle, $0, $1) }
        // Before the first frame, so the boot reads them.
        try CoreError.check(fb_durian_set_machine(handle, settings.system.rawValue, settings.region.rawValue))
        var cab = FbDurianCab(free_play: settings.freePlay ? 1 : 0, coins: (1, 1), credits: (1, 2), demo_sound: 1)
        try CoreError.check(fb_durian_set_cab(handle, &cab))
        setClock()
    }

    deinit {
        fb_durian_destroy(handle)
    }

    /// An snprintf-style string call, read into a Swift string.
    private static func string(_ call: (UnsafeMutablePointer<CChar>?, Int) -> Int) -> String {
        let n = call(nil, 0)
        guard n > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: n + 1)
        _ = buf.withUnsafeMutableBufferPointer { call($0.baseAddress, $0.count) }
        return String(cString: buf)
    }

    func reset() throws {
        try CoreError.check(fb_durian_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_durian_run_frame(handle))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_durian_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_durian_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_durian_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_durian_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_durian_sram_read(handle, out, cap) }
    }

    /// Exactly 67584 bytes, the desktop's `<set>.sav`.
    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_durian_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_durian_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_durian_state_save(handle, out, len) }, free: fb_durian_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_durian_state_load(handle, ptr, len)) }
        // A state carries the calendar as it was; it follows the device.
        setClock()
    }

    /// The MVS calendar follows the device's local time (an AES has none). After create and
    /// after every `loadState`.
    func setClock(_ date: Date = Date()) {
        let local = Int64(date.timeIntervalSince1970) + Int64(TimeZone.current.secondsFromGMT(for: date))
        fb_durian_set_rtc(handle, local)
    }
}
