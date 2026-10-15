import FBCore
import Foundation

/// What sits in the N64 controller's one pak slot (CORE-ABI v1.5 `set_pak`; UI-SPEC §21: a
/// per-game choice, Controller Pak by default).
enum N64Pak: Int, CaseIterable, Identifiable, Sendable {
    case none = 0
    case controllerPak = 1
    case rumblePak = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .controllerPak: "Controller Pak"
        case .rumblePak: "Rumble Pak"
        }
    }
}

/// Starfruit (Nintendo 64) over `fb_starfruit_*`, CORE-ABI v1.5.
///
/// A cartridge image in memory (`.z64`, `.v64` or `.n64`, the core reads the byte order). The
/// picture is variable (256-640 wide) and every frame fills 4:3. Port 0 is plugged in; the stick
/// goes through `setAxes`, the C buttons are mask bits 17-20 (or the right stick).
///
/// Two saves: the cartridge's chip through `sram_*` (`<game_id>.sav`; its size settles when the
/// game first uses it, CORE-ABI v1.5) and the Controller Pak through `card_*` on slot 0
/// (`<game_id>.mpk`, 32 KiB, addressed whether or not it is plugged in). States hold neither.
final class StarfruitCore: FruitCore {
    let fruit = Fruit.starfruit
    let info: CoreInfo
    let display: CoreDisplay
    /// CORE-ABI v1.5 rule (c): "nsme-635a2bff", or "n64-<hash>" for homebrew.
    let gameID: String
    private let handle: OpaquePointer

    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_starfruit_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_starfruit_info(handle))
        display = CoreDisplay(fb_starfruit_display(handle))
        let n = fb_starfruit_game_id(handle, nil, 0)
        if n > 0 {
            var buf = [CChar](repeating: 0, count: n + 1)
            _ = buf.withUnsafeMutableBufferPointer { fb_starfruit_game_id(handle, $0.baseAddress, $0.count) }
            gameID = String(cString: buf)
        } else {
            gameID = ""
        }
    }

    deinit {
        fb_starfruit_destroy(handle)
    }

    /// The pak in port 0's controller. Before the first frame it is simply there; after, the
    /// game sees a pak swap (the app only sets it at create, UI-SPEC §21).
    func setPak(_ pak: N64Pak) {
        fb_starfruit_set_pak(handle, 0, UInt32(pak.rawValue))
    }

    func reset() throws {
        try CoreError.check(fb_starfruit_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_starfruit_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_starfruit_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_starfruit_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_starfruit_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_starfruit_set_input(handle, UInt32(port), mask.rawValue)
    }

    /// Left X, left Y (the stick), right X, right Y (the C buttons past half deflection):
    /// -32768...32767, Y positive down. The core scales the stick to ±80 counts. Holds until the
    /// next call.
    func setAxes(port: Int, _ axes: [Int16]) {
        axes.withUnsafeBufferPointer { fb_starfruit_set_axes(handle, UInt32(port), $0.baseAddress, UInt32($0.count)) }
    }

    /// Port 0's Rumble Pak motor is running.
    var rumbling: Bool {
        var out: [UInt8] = [0, 0]
        out.withUnsafeMutableBufferPointer { fb_starfruit_rumble(handle, 0, $0.baseAddress) }
        return out[0] != 0
    }

    // MARK: The cartridge's save chip

    /// 0 until the game first touches its save chip; re-read on every flush (CORE-ABI v1.5).
    var sramSize: Int {
        fb_starfruit_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { fb_starfruit_sram_read(handle, $0, $1) }
    }

    /// Before the first frame, any of 512, 2048, 32768 or 131072 bytes fixes the chip.
    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_starfruit_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_starfruit_sram_dirty(handle)
    }

    // MARK: The Controller Pak (card slot 0 = port 0)

    /// Always 32768: the pak's bytes are addressed whether or not it is plugged in.
    var pakSize: Int {
        fb_starfruit_card_size(handle, 0)
    }

    func readPak() -> Data {
        readAll(size: pakSize) { fb_starfruit_card_read(handle, 0, $0, $1) }
    }

    func writePak(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_starfruit_card_write(handle, 0, ptr, len)) }
    }

    var pakDirty: Bool {
        fb_starfruit_card_dirty(handle, 0)
    }

    // MARK: States

    /// The core's state (`STFR`: the cartridge's identity, the RDRAM size, the machine). No save
    /// chip and no paks, so a load never rolls a save back. Another game's state is
    /// `FB_ERR_STATE` and changes nothing.
    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_starfruit_state_save(handle, out, len) }, free: fb_starfruit_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_starfruit_state_load(handle, ptr, len)) }
    }
}
