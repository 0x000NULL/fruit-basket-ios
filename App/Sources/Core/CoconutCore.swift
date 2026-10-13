import FBCore
import Foundation

/// Coconut (Atari 2600) over `fb_coconut_*`, CORE-ABI v1.3 (the 4:3 flag and `set_axes` only).
///
/// The picture is the fixed 160x206 window a television shows (PAL 160x250), always 4:3
/// (`CoreDisplay.aspect43`). Two ports: the left and right joysticks. A and B both fire. Port 0
/// also carries the console: Select is GAME SELECT and Start is GAME RESET while held, and each
/// press of L, R or X flips the left difficulty, the right difficulty or TV TYPE (UI-SPEC §15).
/// The app strips those three bits from play input and flips them from Pause (`flip`), so the
/// positions mirrored here always match the core's. A game that polls the paddle ports turns on
/// paddle mode by itself: the d-pad turns the knob and the left stick's X sets it (`setAxes`).
///
/// No saves (`sram_size` 0). States hold the machine, about 51 KB.
final class CoconutCore: FruitCore {
    let fruit = Fruit.coconut
    let info: CoreInfo
    let display: CoreDisplay
    private let handle: OpaquePointer
    /// The mask last sent on each port, so a flip presses one bit on top of it.
    private var lastMask: [InputMask] = [[], []]
    /// The console switches' positions, mirrored from the presses this wrapper sent. The core
    /// keeps them across reset and state load (host inputs), and so does this.
    private(set) var switches = ConsoleSwitches()

    init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_coconut_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.handle = handle
        info = CoreInfo(fb_coconut_info(handle))
        display = CoreDisplay(fb_coconut_display(handle))
    }

    deinit {
        fb_coconut_destroy(handle)
    }

    func reset() throws {
        try CoreError.check(fb_coconut_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_coconut_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_coconut_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_coconut_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_coconut_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        guard port >= 0, port < lastMask.count else { return }
        lastMask[port] = mask
        fb_coconut_set_input(handle, UInt32(port), mask.rawValue)
    }

    /// v1.3 `set_axes`: port p's left X is paddle p's knob in paddle mode (ignored otherwise).
    func setAxes(port: Int, _ axes: [Int16]) {
        axes.withUnsafeBufferPointer { buf in
            fb_coconut_set_axes(handle, UInt32(port), buf.baseAddress, UInt32(buf.count))
        }
    }

    /// Flips one console switch: presses its bit on port 0 on top of the held buttons, then lets
    /// it go. The core flips on the press only.
    func flip(_ toggle: ConsoleSwitches.Toggle) {
        let held = lastMask[0]
        fb_coconut_set_input(handle, 0, held.union(toggle.bit).rawValue)
        fb_coconut_set_input(handle, 0, held.rawValue)
        switches.flip(toggle)
    }

    var sramSize: Int { 0 }

    func readSRAM() -> Data { Data() }

    /// A 2600 keeps no saves; there is never anything to restore.
    func writeSRAM(_ data: Data) throws {
        throw CoreError.save
    }

    var sramDirty: Bool { false }

    func saveState() throws -> Data {
        try takeBuffer({ out, len in fb_coconut_state_save(handle, out, len) }, free: fb_coconut_buffer_free)
    }

    func loadState(_ data: Data) throws {
        try withBytes(data) { ptr, len in try CoreError.check(fb_coconut_state_load(handle, ptr, len)) }
    }
}

/// The 2600 console's three two-position switches (UI-SPEC §15). The defaults are the core's:
/// both difficulties B, TV TYPE colour.
struct ConsoleSwitches: Equatable, Sendable {
    var leftA = false
    var rightA = false
    var blackAndWhite = false

    enum Toggle: CaseIterable, Sendable {
        case leftDifficulty
        case rightDifficulty
        case tvType

        /// The port-0 bit whose press flips it (coconut docs/ffi-v1.3.md, "The input mask").
        var bit: InputMask {
            switch self {
            case .leftDifficulty: .l
            case .rightDifficulty: .r
            case .tvType: .x
            }
        }
    }

    /// The bits play input never carries for Coconut: only Pause flips the switches.
    static let bits: InputMask = [.l, .r, .x]

    mutating func flip(_ toggle: Toggle) {
        switch toggle {
        case .leftDifficulty: leftA.toggle()
        case .rightDifficulty: rightA.toggle()
        case .tvType: blackAndWhite.toggle()
        }
    }

    func isOn(_ toggle: Toggle) -> Bool {
        switch toggle {
        case .leftDifficulty: leftA
        case .rightDifficulty: rightA
        case .tvType: blackAndWhite
        }
    }

    /// The Pause button's label, naming the current position: "Left B", "Right A", "Colour".
    func label(_ toggle: Toggle) -> String {
        switch toggle {
        case .leftDifficulty: leftA ? "Left A" : "Left B"
        case .rightDifficulty: rightA ? "Right A" : "Right B"
        case .tvType: blackAndWhite ? "B&W" : "Colour"
        }
    }
}
