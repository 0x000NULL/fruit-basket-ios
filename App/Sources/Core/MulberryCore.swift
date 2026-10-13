import FBCore
import Foundation

/// Mulberry (Super Nintendo) over `fb_snes_*`, CORE-ABI v1.1.
///
/// 256x224 base at 39375000/655171 Hz (~60.1), two ports. The frame size follows the game: 512
/// wide in hi-res modes, 448 (or 478 with overscan) lines when interlaced. The framebuffer is
/// one stable 512x478 buffer with each frame packed at its own width, so `frameSize` must be
/// read after every `runFrame`. `.smc` copier headers are stripped by the core.
final class MulberryCore: FruitCore {
    let fruit = Fruit.mulberry
    let info: CoreInfo
    let display: CoreDisplay
    /// The cartridge's enhancement chip ("SuperFX", "SA-1", "DSP-1", ...), or "" for none.
    let cartChip: String
    private let handle: OpaquePointer

    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_snes_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_snes_info(handle))
        display = CoreDisplay(fb_snes_display(handle))
        cartChip = String(cString: fb_snes_cart_chip(handle))
    }

    deinit {
        fb_snes_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_snes_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_snes_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_snes_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_snes_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_snes_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_snes_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_snes_sram_size(handle)
    }

    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_snes_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_snes_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_snes_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_snes_state_save(handle, out, len) }, free: fb_snes_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_snes_state_load(handle, ptr, len)) }
    }
}

/// Pixel aspect for SNES pictures (Mulberry mocks: Aspect "8:7 · square" / "4:3 · TV").
/// Square shows each base pixel square (256x224 is 8:7). TV stretches the width by the core's
/// `tv_par` (8/7), the shape a CRT gave it, about 4:3.
enum PixelAspect: String, CaseIterable, Identifiable, Sendable {
    case square
    case tv

    var id: String { rawValue }

    /// Pause's segment titles.
    var title: String {
        switch self {
        case .square: "8:7"
        case .tv: "4:3 · TV"
        }
    }

    /// Pause's segment titles for a fruit. "8:7" and "4:3" are SNES numbers; Kiwi's square
    /// picture is 16:15 and its TV picture about 1.22:1, so it says "Square" and "TV".
    func title(for fruit: Fruit) -> String {
        guard fruit == .kiwi else { return title }
        switch self {
        case .square: return "Square"
        case .tv: return "TV"
        }
    }

    /// Settings' longer titles.
    var settingsTitle: String {
        switch self {
        case .square: "8:7 · square pixels"
        case .tv: "4:3 · TV"
        }
    }

    /// Horizontal stretch for a display: 1, or its `tv_par`.
    func par(for display: CoreDisplay) -> Double {
        self == .tv ? display.tvPar : 1
    }

    /// UserDefaults key, shared by Settings and Pause.
    static let defaultsKey = "snesPixelAspect"

    /// Kiwi and Cherry keep their own choice (Pause only, no Settings row); every other fruit
    /// shares the SNES one.
    static func defaultsKey(for fruit: Fruit) -> String {
        switch fruit {
        case .kiwi: "pceAspect"
        case .cherry: "smsAspect"
        default: defaultsKey
        }
    }

    static func current(defaults: UserDefaults = .standard, fruit: Fruit = .mulberry) -> PixelAspect {
        PixelAspect(rawValue: defaults.string(forKey: defaultsKey(for: fruit)) ?? "") ?? .square
    }
}
