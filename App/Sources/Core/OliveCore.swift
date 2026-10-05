import FBCore
import Foundation

/// Olive (Game Boy / Game Boy Color) over `fb_gb_*`, CORE-ABI v1.1.
///
/// 160x144 at 262144/4389 Hz (~59.73), one port, fixed picture size. Audio is silent until
/// Olive's M5; that is expected.
final class OliveCore: FruitCore {
    let fruit = Fruit.olive
    let info: CoreInfo
    /// CGB mode (v1.1 `fb_gb_is_color`): Color games keep their own colours, and the DMG
    /// palette doesn't apply.
    let isColor: Bool
    private let handle: OpaquePointer

    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_gb_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_gb_info(handle))
        isColor = fb_gb_is_color(handle)
        setClock()
    }

    deinit {
        fb_gb_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_gb_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_gb_run_frame(handle))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_gb_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_gb_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_gb_set_input(handle, UInt32(port), mask.rawValue)
    }

    var sramSize: Int {
        fb_gb_sram_size(handle)
    }

    /// Includes the MBC3 clock record on clock carts; persist exactly these bytes.
    func readSRAM() -> Data {
        readAll(size: sramSize) { out, cap in fb_gb_sram_read(handle, out, cap) }
    }

    func writeSRAM(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_gb_sram_write(handle, ptr, len)) }
    }

    var sramDirty: Bool {
        fb_gb_sram_dirty(handle)
    }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_gb_state_save(handle, out, len) }, free: fb_gb_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_gb_state_load(handle, ptr, len)) }
        // A state carries the clock it was saved with; the cartridge clock follows the device.
        setClock()
    }

    // MARK: Game Boy extras (v1.1)

    /// MBC3 cartridge clock follows the device's local time. Called after init and after
    /// every `loadState`.
    func setClock(_ date: Date = Date()) {
        let local = Int64(date.timeIntervalSince1970) + Int64(TimeZone.current.secondsFromGMT(for: date))
        fb_gb_set_rtc(handle, local)
    }

    /// The four shades for monochrome games. Applied from the next frame. Ignored by the core
    /// for Color games.
    func setPalette(_ palette: DMGPalette) {
        _ = palette.rgb.withUnsafeBufferPointer { fb_gb_set_dmg_palette(handle, $0.baseAddress) }
    }
}

/// The DMG palettes from the Olive mocks (Olive-Pause / Olive-Desk-Palette), lightest first.
enum DMGPalette: String, CaseIterable, Identifiable, Sendable {
    case peaSoup
    case pocket
    case backlight
    case paper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .peaSoup: "Pea soup"
        case .pocket: "Pocket"
        case .backlight: "Backlight"
        case .paper: "Paper"
        }
    }

    /// From Olive-Desk-Palette.
    var blurb: String {
        switch self {
        case .peaSoup: "the first screen"
        case .pocket: "the smaller, greyer one"
        case .backlight: "lit from behind"
        case .paper: "the basket's own"
        }
    }

    /// The four shades as 0xRRGGBB, lightest first.
    var shades: [UInt32] {
        switch self {
        case .peaSoup: [0x9BBC0F, 0x8BAC0F, 0x306230, 0x0F380F]
        case .pocket: [0xC4CFA1, 0x8B956D, 0x4D533C, 0x1F1F1F]
        case .backlight: [0x6FD1B0, 0x3FA588, 0x1E6A5A, 0x0B3B33]
        case .paper: [0xF0E8D8, 0xB8B0A0, 0x6E685C, 0x181818]
        }
    }

    /// `fb_gb_set_dmg_palette`'s 12 bytes: 4 x RGB.
    var rgb: [UInt8] {
        shades.flatMap { [UInt8($0 >> 16 & 0xFF), UInt8($0 >> 8 & 0xFF), UInt8($0 & 0xFF)] }
    }

    // MARK: Choice (UI-SPEC / Olive mocks: "this game" or "every Game Boy game")

    /// UserDefaults key for every Game Boy game's palette.
    static let defaultKey = "dmgPalette"

    static func gameKey(_ game: Game) -> String { "dmgPalette.\(game.relativePath)" }

    /// This game's choice if it has one, else every game's, else Pea soup.
    static func current(for game: Game, defaults: UserDefaults = .standard) -> DMGPalette {
        DMGPalette(rawValue: defaults.string(forKey: gameKey(game)) ?? "")
            ?? DMGPalette(rawValue: defaults.string(forKey: defaultKey) ?? "")
            ?? .peaSoup
    }

    /// Applies to this game only (`everyGame == false`), or becomes every game's palette and
    /// clears this game's own choice.
    static func choose(_ palette: DMGPalette, for game: Game, everyGame: Bool, defaults: UserDefaults = .standard) {
        if everyGame {
            defaults.set(palette.rawValue, forKey: defaultKey)
            defaults.removeObject(forKey: gameKey(game))
        } else {
            defaults.set(palette.rawValue, forKey: gameKey(game))
        }
    }
}

/// Reads a Game Boy ROM header without a core: byte 0x143 is the CGB flag (0x80 works on both,
/// 0xC0 is Color only). Used for library labels and the All / Game Boy / Color chips.
enum GameBoyHeader {
    static func isColor(_ rom: Data) -> Bool {
        guard rom.count > 0x143 else { return false }
        let flag = rom[rom.startIndex + 0x143]
        return flag == 0x80 || flag == 0xC0
    }

    /// Reads only the header bytes from disk.
    static func isColor(fileAt url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return url.pathExtension.lowercased() == "gbc" }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 0x150)) ?? Data()
        return isColor(head)
    }
}
