import FBCore
import Foundation

/// Cherry (Master System / Game Gear) over `fb_cherry_*`, CORE-ABI v1.3 (mapped with v1.0 and
/// v1.1 calls plus `create_named`).
///
/// Created with the file name, so ".gg" makes a Game Gear and "(Japan)" a Japanese Master System
/// (with the FM unit). A Master System frame is the 256x224 TV picture (192 VDP lines between
/// border bands) with 8:7 TV pixels and two ports; a Game Gear's is 160x144 with square pixels
/// and one port. Bit Start is the Master System's Pause button or the Game Gear's Start.
///
/// Cart RAM is always 32 KB, and a cart can't say whether it has a battery: the game decides by
/// writing it. So the `.sav` is kept only once the game has written cart RAM, or when one
/// already existed (`batterySaveKnown`). States carry cart RAM and loading one rolls it back,
/// so every load arms a one-generation `.sav.bak` before the next battery write
/// (`consumeSaveBackup`; UI-SPEC §17).
final class CherryCore: FruitCore {
    let fruit = Fruit.cherry
    let info: CoreInfo
    let display: CoreDisplay
    private let handle: OpaquePointer
    /// The game has written cart RAM, or a save was restored into it.
    private var written = false
    /// A state was loaded since the last battery write.
    private var backupArmed = false

    /// `fileName`: the image's file name (its extension and region tags), or nil for the header.
    init(rom: Data, fileName: String? = nil) throws {
        var status = FB_OK
        let handle: OpaquePointer? = withBytes(rom) { ptr, len in
            guard let fileName else { return fb_cherry_create(ptr, len, nil, 0, &status) }
            return fileName.withCString { fb_cherry_create_named(ptr, len, $0, &status) }
        }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_cherry_info(handle))
        display = CoreDisplay(fb_cherry_display(handle))
    }

    deinit {
        fb_cherry_destroy(handle)
    }

    /// A Game Gear (160x144, one port), as the core decided at create.
    var isGameGear: Bool { info.width == 160 }

    func reset() throws {
        try CoreError.check(fb_cherry_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_cherry_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_cherry_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_cherry_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_cherry_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_cherry_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_cherry_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_cherry_sram_read(handle, out, cap) }
    }

    /// Exactly 32768 bytes (`FB_ERR_SAVE` otherwise).
    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_cherry_sram_write(handle, ptr, len)) }
        written = true
    }

    var sramDirty: Bool {
        let dirty = fb_cherry_sram_dirty(handle)
        if dirty { written = true }
        return dirty
    }

    var batterySaveKnown: Bool {
        _ = sramDirty
        return written
    }

    func consumeSaveBackup() -> Bool {
        defer { backupArmed = false }
        return backupArmed
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_cherry_state_save(handle, out, len) }, free: fb_cherry_buffer_free)
    }

    /// Rolls cart RAM back to the state's (and marks it dirty when that changed it), so the next
    /// battery write first keeps a backup of the file.
    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_cherry_state_load(handle, ptr, len)) }
        backupArmed = true
    }
}
