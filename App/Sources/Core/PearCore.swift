import FBCore
import Foundation

/// Pear (Nintendo DS) over `fb_pear_*`, CORE-ABI v1.2.
///
/// One 256x384 frame at 16756991/280095 Hz (~59.83), one port with all twelve buttons: the
/// top screen in rows 0-191 and the bottom (touch) screen in rows 192-383, as `screens` says.
/// The app draws each screen where its layout wants and sends stylus touches through
/// `setTouch`. No BIOS (HLE).
///
/// Saves: a DS header doesn't give the save chip's size, so `sramSize` is 0 until the game
/// first uses the chip, or until a restored `.sav` sizes it (v1.2 rules a and b). States carry
/// the chip (about 5.3 MB each). Touch and lid are host inputs: they survive `reset` and
/// `loadState` (rule d).
///
/// `runFrame` is synchronous, but inside it the 3D engine renders on worker threads, which ask
/// for QoS user-interactive themselves; the emulation thread must run at that QoS too
/// (`EmulationLoop` does), or a frame can stall on an efficiency core.
final class PearCore: FruitCore {
    let fruit = Fruit.pear
    let info: CoreInfo
    let display: CoreDisplay
    let screens: [CoreScreen]
    private let handle: OpaquePointer

    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_pear_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_pear_info(handle))
        display = CoreDisplay(fb_pear_display(handle))
        screens = CoreScreen.list(fb_pear_screens(handle))
    }

    deinit {
        fb_pear_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_pear_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_pear_run_frame(handle))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_pear_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_pear_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_pear_set_input(handle, UInt32(port), mask.rawValue)
    }

    /// Bottom-screen pixels (0..255, 0..191). A point off the screen lifts the pen, as nil does.
    func setTouch(_ point: (x: Int, y: Int)?) {
        if let point {
            fb_pear_set_touch(handle, true, Int32(clamping: point.x), Int32(clamping: point.y))
        } else {
            fb_pear_set_touch(handle, false, 0, 0)
        }
    }

    /// The hinge: closed sends a game that supports it to sleep (black frames, silence; the
    /// frame and audio contracts hold). A player action from Pause, never automatic.
    func setLid(closed: Bool) {
        fb_pear_set_lid(handle, closed)
    }

    var sramSize: Int {
        fb_pear_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_pear_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_pear_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_pear_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_pear_state_save(handle, out, len) }, free: fb_pear_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_pear_state_load(handle, ptr, len)) }
    }
}
