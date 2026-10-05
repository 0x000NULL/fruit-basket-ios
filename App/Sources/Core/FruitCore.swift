import FBCore
import Foundation

/// The fruits built into the app.
enum Fruit: String, CaseIterable, Identifiable, Sendable {
    case strawberry
    case crabapple
    /// Game Boy and Game Boy Color (CORE-ABI v1.1, `fb_gb_*`).
    case olive

    var id: String { rawValue }

    var name: String {
        switch self {
        case .strawberry: "Strawberry"
        case .crabapple: "Crabapple"
        case .olive: "Olive"
        }
    }

    /// Console label. Olive games are labelled GB or GBC per game (`Game.systemLabel`).
    var system: String {
        switch self {
        case .strawberry: "GBA"
        case .crabapple: "NES"
        case .olive: "GB"
        }
    }

    /// Every console the fruit plays, for the Basket and First run ("GB · GBC").
    var consoles: String {
        switch self {
        case .olive: "GB · GBC"
        default: system
        }
    }

    /// "No. N" in the mockups.
    var number: Int {
        switch self {
        case .strawberry: 2
        case .crabapple: 7
        case .olive: 9
        }
    }

    var romExtensions: [String] {
        switch self {
        case .strawberry: ["gba"]
        case .crabapple: ["nes"]
        case .olive: ["gb", "gbc"]
        }
    }

    /// The linked FFI crate's version, e.g. "1.7.0+10de245".
    var coreVersion: String {
        switch self {
        case .strawberry: String(cString: fbcore_gba_version())
        case .crabapple: String(cString: fbcore_nes_version())
        case .olive: String(cString: fbcore_gb_version())
        }
    }

    static func forExtension(_ ext: String) -> Fruit? {
        allCases.first { $0.romExtensions.contains(ext.lowercased()) }
    }

    func makeCore(rom: Data) throws -> any FruitCore {
        switch self {
        case .strawberry: try GBACore(rom: rom)
        case .crabapple: try NESCore(rom: rom)
        case .olive: try OliveCore(rom: rom)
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

/// CORE-ABI's input mask: GBA hardware bit order, one layout for both cores. NES ignores L/R.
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
    /// `info.width * info.height` RGBA8888 pixels (R,G,B,A in memory, A = 255), row stride
    /// `width * 4`. Valid until the next `runFrame`, `loadState`, `reset` or deinit. After
    /// `reset`/`loadState` it still shows the old picture until the next `runFrame`.
    var framebuffer: UnsafePointer<UInt8> { get }
    /// Up to `maxFrames` stereo frames (interleaved Int16 L,R) at 48 kHz; returns frames written.
    /// Call it every frame and loop while it returns `maxFrames`.
    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int
    func setInput(port: Int, mask: InputMask)

    var sramSize: Int { get }
    /// Exactly the bytes to persist as the `.sav` (GBA clock carts include an RTC record).
    /// A complete read clears `sramDirty`.
    func readSRAM() -> Data
    /// Call after init, before the first frame, with exactly what `readSRAM` returned.
    func writeSRAM(_ data: Data) throws
    var sramDirty: Bool { get }

    func saveState() throws -> Data
    func loadState(_ data: Data) throws
}

extension FruitCore {
    var framebufferByteCount: Int { info.width * info.height * 4 }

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
