import FBCore
import Foundation

/// Fig (PlayStation) over `fb_fig_*`, CORE-ABI v1.3.
///
/// A disc game boots from its files through FbFile read callbacks (`init(disc:)`, `DiscFiles`);
/// a PS-X EXE boots from memory (`init(rom:)`). The base picture is 320x240 (PAL 288) and every
/// frame, whatever its size (256-640 wide, interlaced up to 512 lines), fills the same 4:3
/// rectangle (`CoreDisplay.aspect43`). Two ports: a DualShock on port 0 (digital mode until the
/// game or the Analog button switches it), nothing on port 1.
///
/// Memory card 1 is the v1.0 battery save (`sram_*`, always 131072 bytes); card 2 stays empty.
/// States hold the machine only, never the disc or the cards (v1.3 §6): a state loads only with
/// its own disc inserted.
final class FigCore: FruitCore {
    let fruit = Fruit.fig
    let info: CoreInfo
    let display: CoreDisplay
    private let handle: OpaquePointer
    /// The inserted disc's files, kept open while the core may read them.
    private var disc: DiscFiles?

    /// A PS-X EXE in memory (homebrew, the golden), NTSC, with the drive empty.
    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_fig_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_fig_info(handle))
        display = CoreDisplay(fb_fig_display(handle))
    }

    /// Boots a disc (a cue and its bins, or one .iso/.bin).
    init(disc: DiscFiles) throws {
        var status = FB_OK
        let handle = disc.withFbFiles { files, count in fb_fig_create_disc(files, count, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        self.disc = disc
        info = CoreInfo(fb_fig_info(handle))
        display = CoreDisplay(fb_fig_display(handle))
    }

    deinit {
        // The core may read the disc until destroy returns; `disc` is released after this.
        fb_fig_destroy(handle)
    }

    /// The inserted disc's identity, SYSTEM.CNF's boot file ("SCUS_941.63"); "" for an EXE or
    /// an empty drive.
    var discID: String {
        let n = fb_fig_disc_id(handle, nil, 0)
        guard n > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: n + 1)
        fb_fig_disc_id(handle, &buf, buf.count)
        return String(cString: buf)
    }

    /// The disc_id a disc would report, from a short-lived core (for keying a disc before it is
    /// played, e.g. on a swap). nil if the core refuses the disc.
    static func discID(of disc: DiscFiles) -> String? {
        (try? FigCore(disc: disc))?.discID
    }

    /// Swaps the disc (v1.3 `set_disc`): the core holds the lid open for 60 emulated frames,
    /// then closes it on the new disc, so the swap completes after the game runs on. On a refused
    /// disc nothing changes and the old one stays in.
    func setDisc(_ new: DiscFiles) throws {
        try new.withFbFiles { files, count in try CoreError.check(fb_fig_set_disc(handle, files, count)) }
        // The replaced disc's files are no longer read once set_disc has returned.
        disc = new
    }

    func reset() throws {
        try CoreError.check(fb_fig_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_fig_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_fig_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_fig_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_fig_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_fig_set_input(handle, UInt32(port), mask.rawValue)
    }

    /// Left X, left Y, right X, right Y: -32768...32767, X positive right, Y positive down.
    /// Read by the game only while the pad is in analog mode. Holds until the next call.
    func setAxes(port: Int, _ axes: [Int16]) {
        axes.withUnsafeBufferPointer { fb_fig_set_axes(handle, UInt32(port), $0.baseAddress, UInt32($0.count)) }
    }

    /// The DualShock's analog LED (the game may switch it itself), read after a frame.
    func padAnalog(port: Int) -> Bool {
        fb_fig_pad_analog(handle, UInt32(port))
    }

    var sramSize: Int {
        fb_fig_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_fig_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_fig_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_fig_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_fig_state_save(handle, out, len) }, free: fb_fig_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_fig_state_load(handle, ptr, len)) }
    }
}
