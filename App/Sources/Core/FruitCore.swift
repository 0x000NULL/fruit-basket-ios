import FBCore
import Foundation

/// The fruits built into the app.
enum Fruit: String, CaseIterable, Identifiable, Sendable {
    case strawberry
    case crabapple
    /// Game Boy and Game Boy Color (CORE-ABI v1.1, `fb_gb_*`).
    case olive
    /// Super Nintendo (CORE-ABI v1.1, `fb_snes_*`): variable frame size, 8:7 pixels.
    case mulberry
    /// Nintendo DS (CORE-ABI v1.2, `fb_pear_*`): two screens stacked in one 256x384 frame, the
    /// bottom one a touch screen.
    case pear
    /// PlayStation (CORE-ABI v1.3, `fb_fig_*`): disc games are folders read through FbFile
    /// callbacks, every frame fills 4:3, DualShock buttons and sticks.
    case fig
    /// Atari 2600 (CORE-ABI v1.3, `fb_coconut_*`): a fixed 4:3 window, one-button joysticks or
    /// paddles, and the console's switches on port 0. No saves.
    case coconut
    /// PC Engine / TurboGrafx-16 (CORE-ABI v1.3, `fb_kiwi_*`): variable width with 8:7 TV
    /// pixels, the region from the file name and an optional 6-button pad.
    case kiwi
    /// Master System and Game Gear (CORE-ABI v1.3, `fb_cherry_*`): created with the file name,
    /// cart RAM kept only once the game writes it, and states that roll it back.
    case cherry
    /// Neo Geo MVS / AES (CORE-ABI v1.4, `fb_durian_*`): zip sets read through FbFile callbacks,
    /// saves and states keyed on the set name, a per-game machine.
    case durian
    /// Genesis / Mega Drive (CORE-ABI v1.3, `fb_plum_*`): 256 or 320 wide, every frame 4:3, a
    /// six-face pad when the cart's header lists one.
    case plum
    /// PlayStation Portable (CORE-ABI v1.6, `fb_kumquat_*`): UMD images read through FbFile
    /// callbacks, a fixed 480x272, the memory stick a folder, on the frame queue.
    case kumquat
    /// Nintendo 64 (CORE-ABI v1.5, `fb_starfruit_*`): a cartridge in memory, every frame 4:3,
    /// the stick and the C buttons, the save chip plus a Controller Pak, on the frame queue.
    case starfruit

    var id: String { rawValue }

    var name: String {
        switch self {
        case .strawberry: "Strawberry"
        case .crabapple: "Crabapple"
        case .olive: "Olive"
        case .mulberry: "Mulberry"
        case .pear: "Pear"
        case .fig: "Fig"
        case .coconut: "Coconut"
        case .kiwi: "Kiwi"
        case .cherry: "Cherry"
        case .durian: "Durian"
        case .plum: "Plum"
        case .kumquat: "Kumquat"
        case .starfruit: "Starfruit"
        }
    }

    /// Console label. Olive games are labelled GB or GBC per game, Cherry games SMS or GG
    /// (`GameStore.systemLabel`).
    var system: String {
        switch self {
        case .strawberry: "GBA"
        case .crabapple: "NES"
        case .olive: "GB"
        case .mulberry: "SNES"
        case .pear: "DS"
        case .fig: "PS1"
        case .coconut: "2600"
        case .kiwi: "PCE"
        case .cherry: "SMS"
        case .durian: "Neo Geo"
        case .plum: "Genesis"
        case .kumquat: "PSP"
        case .starfruit: "N64"
        }
    }

    /// Every console the fruit plays, for the Basket and First run ("GB · GBC").
    var consoles: String {
        switch self {
        case .olive: "GB · GBC"
        case .kiwi: "PCE · TG16"
        case .cherry: "SMS · GG"
        case .plum: "Genesis · Mega Drive"
        default: system
        }
    }

    /// "No. N" in the mockups.
    var number: Int {
        switch self {
        case .strawberry: 2
        case .crabapple: 7
        case .olive: 9
        case .mulberry: 8
        case .pear: 10
        case .fig: 4
        case .coconut: 22
        case .kiwi: 18
        case .cherry: 17
        case .durian: 21
        case .plum: 11
        case .kumquat: 14
        case .starfruit: 5
        }
    }

    var romExtensions: [String] {
        switch self {
        case .strawberry: ["gba"]
        case .crabapple: ["nes"]
        case .olive: ["gb", "gbc"]
        case .mulberry: ["sfc", "smc"]
        case .pear: ["nds"]
        // Loose PS-X EXEs only. Disc images (.cue/.bin/.iso, .m3u) live in game folders and are
        // routed by the importer (UI-SPEC §14), never by extension alone.
        case .fig: ["exe"]
        // Not .bin: a lone .bin is a PS1 disc image (UI-SPEC §14).
        case .coconut: ["a26"]
        case .kiwi: ["pce"]
        case .cherry: ["sms", "gg"]
        // Loose .neo files. Zip sets are routed by the importer (a P-ROM member), never by
        // extension alone (UI-SPEC §18).
        case .durian: ["neo"]
        // Not .bin: a lone .bin is a PS1 disc image (UI-SPEC §14).
        case .plum: ["md", "gen", "smd"]
        // UMD images and homebrew. An .iso is Kumquat's only when the probe takes it (a
        // PSP_GAME); a PS1 .iso stays Fig's (the importer routes it, UI-SPEC §20). Not .prx.
        case .kumquat: ["iso", "cso", "chd", "pbp", "elf"]
        // Any byte order: the core reads it from the first word (UI-SPEC §21).
        case .starfruit: ["z64", "n64", "v64"]
        }
    }

    /// The battery save's extension beside the ROM: `.srm` for SNES (what SNES emulators and
    /// flash carts use), `.mcd` for PS1 memory card 1 (the raw 128 KiB card image other PS1
    /// emulators use), `.sav` otherwise.
    var saveExtension: String {
        switch self {
        case .mulberry: "srm"
        case .fig: "mcd"
        default: "sav"
        }
    }

    /// The linked FFI crate's version, e.g. "1.7.0+62d08f2".
    var coreVersion: String {
        switch self {
        case .strawberry: String(cString: fbcore_gba_version())
        case .crabapple: String(cString: fbcore_nes_version())
        case .olive: String(cString: fbcore_gb_version())
        case .mulberry: String(cString: fbcore_snes_version())
        case .pear: String(cString: fbcore_pear_version())
        case .fig: String(cString: fbcore_fig_version())
        case .coconut: String(cString: fbcore_coconut_version())
        case .kiwi: String(cString: fbcore_kiwi_version())
        case .cherry: String(cString: fbcore_cherry_version())
        case .durian: String(cString: fbcore_durian_version())
        case .plum: String(cString: fbcore_plum_version())
        case .kumquat: String(cString: fbcore_kumquat_version())
        case .starfruit: String(cString: fbcore_starfruit_version())
        }
    }

    static func forExtension(_ ext: String) -> Fruit? {
        allCases.first { $0.romExtensions.contains(ext.lowercased()) }
    }

    /// `game` gives the per-game choices a core takes at create (Kiwi: the region from the file
    /// name, the 6-button pad; Cherry: the file name, for the system and region).
    func makeCore(rom: Data, game: Game? = nil) throws -> any FruitCore {
        switch self {
        case .strawberry: try GBACore(rom: rom)
        case .crabapple: try NESCore(rom: rom)
        case .olive: try OliveCore(rom: rom)
        case .mulberry: try MulberryCore(rom: rom)
        case .pear: try PearCore(rom: rom)
        // A loose EXE; disc games boot through FigCore(disc:) (GameSession).
        case .fig: try FigCore(rom: rom)
        case .coconut: try CoconutCore(rom: rom)
        case .kiwi:
            try KiwiCore(rom: rom,
                         us: KiwiRegion.isUS(fileName: game?.url.lastPathComponent ?? ""),
                         sixButton: game.map { UserDefaults.standard.bool(forKey: LauncherPrefs.sixButtonKey($0)) } ?? false)
        case .cherry: try CherryCore(rom: rom, fileName: game?.url.lastPathComponent)
        // A .neo in memory; Library games boot through their files (GameSession.bootDurian).
        case .durian: try DurianCore(rom: rom)
        case .plum: try PlumCore(rom: rom)
        // A .pbp or .elf in memory; UMD images boot through KumquatCore(image:) (GameSession).
        case .kumquat: try KumquatCore(rom: rom)
        // Library games boot through GameSession.bootStarfruit (the pak, the .mpk).
        case .starfruit: try StarfruitCore(rom: rom)
        }
    }
}

/// `FbInfo`, in Swift types.
struct CoreInfo: Equatable, Sendable {
    var width: Int
    var height: Int
    var fpsNum: UInt32
    var fpsDen: UInt32
    var sampleRate: Int
    var ports: Int

    var fps: Double { Double(fpsNum) / Double(fpsDen) }

    init(_ i: FbInfo) {
        width = Int(i.width)
        height = Int(i.height)
        fpsNum = i.fps_num
        fpsDen = i.fps_den
        sampleRate = Int(i.sample_rate)
        ports = Int(i.ports)
    }
}

/// CORE-ABI's input mask: GBA hardware bit order, one layout for every core. NES ignores L/R;
/// X and Y (v1.1, bits 10/11) are SNES, DS and PS1 only and the v1.0 cores ignore them; bits
/// 12-16 (v1.3) are PS1 only (and L2 is the N64's Z). PSP uses 0-11, the faces by position.
/// N64 (v1.5): B = A, Y = B, L2 = Z, and bits 17-20 the C buttons. The 2600 reads L, R and X on port 0 as console switches.
struct InputMask: OptionSet, Hashable, Sendable {
    let rawValue: UInt32

    static let a = InputMask(rawValue: 1 << 0)
    static let b = InputMask(rawValue: 1 << 1)
    static let select = InputMask(rawValue: 1 << 2)
    static let start = InputMask(rawValue: 1 << 3)
    static let right = InputMask(rawValue: 1 << 4)
    static let left = InputMask(rawValue: 1 << 5)
    static let up = InputMask(rawValue: 1 << 6)
    static let down = InputMask(rawValue: 1 << 7)
    static let r = InputMask(rawValue: 1 << 8)
    static let l = InputMask(rawValue: 1 << 9)
    static let x = InputMask(rawValue: 1 << 10)
    static let y = InputMask(rawValue: 1 << 11)
    /// v1.3, PS1: the second shoulders, the stick buttons, and the DualShock's Analog button.
    static let l2 = InputMask(rawValue: 1 << 12)
    static let r2 = InputMask(rawValue: 1 << 13)
    static let l3 = InputMask(rawValue: 1 << 14)
    static let r3 = InputMask(rawValue: 1 << 15)
    static let analog = InputMask(rawValue: 1 << 16)
    /// v1.5, N64: the C buttons (every other core ignores bits above 16).
    static let cUp = InputMask(rawValue: 1 << 17)
    static let cDown = InputMask(rawValue: 1 << 18)
    static let cLeft = InputMask(rawValue: 1 << 19)
    static let cRight = InputMask(rawValue: 1 << 20)
}

/// `FbDisplay` (CORE-ABI v1.1), in Swift types. v1.0 cores get one built from `FbInfo`: a fixed
/// size and square pixels.
struct CoreDisplay: Equatable, Sendable {
    /// The picture's size in lo-res pixels: what integer scale is measured against. Hi-res and
    /// interlaced frames are drawn into the same rectangle.
    var baseWidth: Int
    var baseHeight: Int
    /// The largest frame the core can produce (the framebuffer's capacity).
    var maxWidth: Int
    var maxHeight: Int
    /// Pixel aspect ratio of a base pixel on a TV (SNES: 8/7).
    var tvParNum: Int
    var tvParDen: Int
    /// The frame size can change between frames (`fb_<x>_frame_size`).
    var variableSize: Bool
    /// v1.3 `FB_DISPLAY_ASPECT_4_3`: every frame fills a 4:3 picture of the base height,
    /// whatever its own size. It wins over `logicalSize` (UI-SPEC §14).
    var aspect43 = false

    init(_ d: FbDisplay) {
        baseWidth = Int(d.base_width)
        baseHeight = Int(d.base_height)
        maxWidth = Int(d.max_width)
        maxHeight = Int(d.max_height)
        tvParNum = Int(max(d.tv_par_num, 1))
        tvParDen = Int(max(d.tv_par_den, 1))
        variableSize = d.flags & FB_DISPLAY_VARIABLE_SIZE.rawValue != 0
        aspect43 = d.flags & UInt32(FB_DISPLAY_ASPECT_4_3) != 0
    }

    init(fixed info: CoreInfo) {
        baseWidth = info.width
        baseHeight = info.height
        maxWidth = info.width
        maxHeight = info.height
        tvParNum = 1
        tvParDen = 1
        variableSize = false
    }

    var tvPar: Double { Double(tvParNum) / Double(tvParDen) }

    /// The picture the renderer lays out, in base pixels plus a horizontal stretch: a 4:3
    /// display is its base size stretched to 4:3 (PAL 320x288 by 1.2), whatever the frame's own
    /// size; otherwise the frame's logical size and `par`.
    func picture(frameWidth w: Int, frameHeight h: Int, par: Double) -> (native: (width: Int, height: Int), par: Double) {
        guard aspect43 else { return (logicalSize(frameWidth: w, frameHeight: h), par) }
        let bw = max(baseWidth, 1)
        let bh = max(baseHeight, 1)
        return ((bw, bh), 4.0 / 3.0 * Double(bh) / Double(bw))
    }

    /// A frame's size in base pixels: 512-wide hi-res frames count as the base width, and
    /// interlaced frames (over 1.5x the base height) as half their height.
    func logicalSize(frameWidth w: Int, frameHeight h: Int) -> (width: Int, height: Int) {
        guard variableSize else { return (max(w, 1), max(h, 1)) }
        let width = w > baseWidth ? baseWidth : w
        // Interlaced only when over 1.5x the base height: SNES 448/478 over 224 halve, but
        // Kiwi's 224-242 lines over 240 (max 263 is overscan, not interlace) don't.
        let height = h * 2 > baseHeight * 3 ? h / 2 : h
        return (max(width, 1), max(height, 1))
    }
}

/// One screen inside the frame (CORE-ABI v1.2 `FbScreenRect`), in framebuffer pixels.
struct CoreScreen: Equatable, Sendable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    /// Touches on this screen go to `FruitCore.setTouch`, in this screen's own pixels.
    var touch: Bool

    init(x: Int, y: Int, width: Int, height: Int, touch: Bool) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.touch = touch
    }

    init(_ r: FbScreenRect) {
        self.init(x: Int(r.x), y: Int(r.y), width: Int(r.w), height: Int(r.h), touch: r.touch != 0)
    }

    /// `FbScreens` as a list: its first `count` entries (at most `FB_MAX_SCREENS`). C's
    /// `screen[4]` arrives in Swift as a 4-tuple, read here as a buffer of rects.
    static func list(_ screens: FbScreens) -> [CoreScreen] {
        var screens = screens
        let count = min(Int(screens.count), Int(FB_MAX_SCREENS))
        return withUnsafeBytes(of: &screens.screen) { raw in
            raw.bindMemory(to: FbScreenRect.self).prefix(count).map(CoreScreen.init)
        }
    }
}

/// A non-OK `FbStatus`.
enum CoreError: Error, Equatable {
    case argument
    case rom
    case bios
    case state
    case save
    case panic
    case unknown(UInt32)

    init(_ status: FbStatus) {
        switch status {
        case FB_ERR_ARG: self = .argument
        case FB_ERR_ROM: self = .rom
        case FB_ERR_BIOS: self = .bios
        case FB_ERR_STATE: self = .state
        case FB_ERR_SAVE: self = .save
        case FB_ERR_PANIC: self = .panic
        default: self = .unknown(status.rawValue)
        }
    }

    static func check(_ status: FbStatus) throws {
        if status != FB_OK { throw CoreError(status) }
    }
}

/// One emulator core behind CORE-ABI v1.
///
/// Not thread-safe (CORE-ABI): call a core from one thread at a time. In the app that is the
/// emulation thread; audio leaves it through `AudioRing`, pictures through `FrameStore`.
protocol FruitCore: AnyObject {
    var fruit: Fruit { get }
    var info: CoreInfo { get }

    func reset() throws
    /// Runs to the next V-Blank.
    func runFrame() throws
    /// v1.1 `FbDisplay`; v1.0 cores report their fixed `info` size (the default).
    var display: CoreDisplay { get }
    /// The size of the current frame (v1.1 `frame_size`); the fixed `info` size by default.
    var frameSize: (width: Int, height: Int) { get }
    /// `frameSize.width * frameSize.height` RGBA8888 pixels (R,G,B,A in memory, A = 255), row
    /// stride `width * 4`, packed at the frame's width. Valid until the next `runFrame`, `loadState`, `reset` or deinit. After
    /// `reset`/`loadState` it still shows the old picture until the next `runFrame`.
    var framebuffer: UnsafePointer<UInt8> { get }
    /// Up to `maxFrames` stereo frames (interleaved Int16 L,R) at 48 kHz; returns frames written.
    /// Call it every frame and loop while it returns `maxFrames`.
    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int
    func setInput(port: Int, mask: InputMask)

    /// v1.2 `screens`: the screens a multi-screen frame holds, constant for the core's
    /// lifetime. Empty (the default) means the whole frame is one picture.
    var screens: [CoreScreen] { get }
    /// v1.2 `set_touch`: the stylus on the touch screen, in its own pixels; nil lifts it. Holds
    /// until the next call, so call it per change. A no-op for cores without a touch screen.
    func setTouch(_ point: (x: Int, y: Int)?)

    /// Battery save size, 0 if none. A DS core reports 0 until the game first touches its save
    /// chip (CORE-ABI v1.2 rule a), so re-read it rather than caching it.
    var sramSize: Int { get }
    /// Exactly the bytes to persist as the `.sav` (GBA clock carts include an RTC record).
    /// A complete read clears `sramDirty`.
    func readSRAM() -> Data
    /// Call after init, before the first frame, with exactly what `readSRAM` returned. A DS core
    /// takes it while `sramSize` is still 0 and sizes its chip from it (v1.2 rule b).
    func writeSRAM(_ data: Data) throws
    var sramDirty: Bool { get }
    /// The `.sav` is worth keeping: `sramSize > 0` (the default). Cherry: only once the game has
    /// written cart RAM, or a save was restored (UI-SPEC §17).
    var batterySaveKnown: Bool { get }
    /// True once after a state load rolled the save back (Cherry): keep a `.sav.bak` before
    /// the next battery write. False by default.
    func consumeSaveBackup() -> Bool

    /// Port 0's rumble motor is running (N64 Rumble Pak, CORE-ABI v1.5 `rumble`). Read on the
    /// loop thread after each frame; false by default.
    var rumbling: Bool { get }

    func saveState() throws -> Data
    func loadState(_ data: Data) throws
}

extension FruitCore {
    var display: CoreDisplay { CoreDisplay(fixed: info) }
    var frameSize: (width: Int, height: Int) { (info.width, info.height) }
    var screens: [CoreScreen] { [] }
    func setTouch(_ point: (x: Int, y: Int)?) {}
    var batterySaveKnown: Bool { sramSize > 0 }
    func consumeSaveBackup() -> Bool { false }
    var rumbling: Bool { false }

    var framebufferByteCount: Int {
        let size = frameSize
        return size.width * size.height * 4
    }

    /// Copies the current frame to `store` at its own size (loop thread).
    func publishFrame(to store: FrameStore) {
        let size = frameSize
        store.publish(framebuffer, width: size.width, height: size.height)
    }

    /// The current picture as bytes (copies; for thumbnails and tests).
    func framebufferData() -> Data {
        Data(bytes: framebuffer, count: framebufferByteCount)
    }
}

// MARK: - Shared plumbing for the two C function sets

/// Calls `body` with a pointer to `data`'s bytes (nil when empty, which the cores reject as
/// FB_ERR_ARG rather than crashing).
@inline(__always)
func withBytes<R>(_ data: Data, _ body: (UnsafePointer<UInt8>?, Int) throws -> R) rethrows -> R {
    try data.withUnsafeBytes { raw in
        try body(raw.bindMemory(to: UInt8.self).baseAddress, raw.count)
    }
}

/// Reads a whole SRAM through `read(out, cap) -> copied`.
func readAll(size: Int, _ read: (UnsafeMutablePointer<UInt8>, Int) -> Int) -> Data {
    guard size > 0 else { return Data() }
    var data = Data(count: size)
    let copied = data.withUnsafeMutableBytes { raw in
        read(raw.bindMemory(to: UInt8.self).baseAddress!, size)
    }
    data.count = copied
    return data
}

/// Runs a `state_save`-shaped call and frees the core's buffer with `free`.
func takeBuffer(
    _ save: (UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>, UnsafeMutablePointer<Int>) -> FbStatus,
    free: (UnsafeMutablePointer<UInt8>?, Int) -> Void
) throws -> Data {
    var ptr: UnsafeMutablePointer<UInt8>?
    var len = 0
    try CoreError.check(save(&ptr, &len))
    defer { free(ptr, len) }
    guard let ptr else { throw CoreError.state }
    return Data(bytes: ptr, count: len)
}
