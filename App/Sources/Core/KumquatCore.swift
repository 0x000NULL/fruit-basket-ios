import FBCore
import Foundation

/// Kumquat (PlayStation Portable) over `fb_kumquat_*`, CORE-ABI v1.6.
///
/// A UMD image (`.iso`, `.cso`, `.chd`) boots through FbFile read callbacks (`init(image:)`) and
/// is read while the game runs, so a 1.8 GB image is never loaded; a homebrew `.pbp` or `.elf`
/// boots from memory (`init(rom:)`). The picture is a fixed 480x272 with square pixels; one port,
/// the PSP's buttons by position and the nub on `setAxes`.
///
/// There's no battery save: games save to the memory stick, a folder the app owns
/// (`setMemstick`, UI-SPEC §20), counted by `memstickWrites`. States hold neither the image nor
/// the stick. A PSP state is about 36 MB, so this wrapper stores it LZ4-compressed and
/// decompresses it before loading (UI-SPEC §20).
final class KumquatCore: FruitCore {
    let fruit = Fruit.kumquat
    let info: CoreInfo
    let display: CoreDisplay
    /// "ulus10002", or "psp-<hash>" for homebrew: what states, covers and play time key on.
    let gameID: String
    /// The PARAM.SFO's TITLE ("" if none).
    let title: String
    private let handle: OpaquePointer
    /// The image's file, kept open while the core may read it (until destroy).
    private var image: DiscFiles?

    /// A `.pbp` or `.elf` in memory.
    convenience init(rom: Data) throws {
        var status = FB_OK
        let handle = withBytes(rom) { ptr, len in fb_kumquat_create(ptr, len, nil, 0, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.init(handle: handle, image: nil)
    }

    /// A UMD image, read through its file while the game runs.
    convenience init(image url: URL) throws {
        let files = try DiscFiles(Self.disc(url))
        var status = FB_OK
        let handle = files.withFbFiles { list, count in fb_kumquat_create_disc(list, count, &status) }
        guard let handle else { throw CoreError(status == FB_OK ? FB_ERR_ROM : status) }
        self.init(handle: handle, image: files)
    }

    private init(handle: OpaquePointer, image: DiscFiles?) {
        self.handle = handle
        self.image = image
        info = CoreInfo(fb_kumquat_info(handle))
        display = CoreDisplay(fb_kumquat_display(handle))
        gameID = Self.string { fb_kumquat_game_id(handle, $0, $1) }
        title = Self.string { fb_kumquat_title(handle, $0, $1) }
    }

    deinit {
        // The core may read the image until destroy returns; `image` is released after this.
        fb_kumquat_destroy(handle)
    }

    /// One file as the one-file "disc" FbFile wants.
    private static func disc(_ url: URL) -> Disc {
        Disc(label: url.lastPathComponent, files: [DiscFileRef(name: url.lastPathComponent, url: url)])
    }

    /// What the core-less probe says about a file.
    struct Probe: Equatable, Codable {
        var gameID: String
        var title: String
        var encrypted: Bool
    }

    /// The core-less probe (v1.6): a UMD image's or an executable's game_id, title and whether
    /// it's encrypted, read from its PARAM.SFO without booting. nil for anything Kumquat
    /// refuses (not an image, a damaged one, a PS1 disc).
    static func probe(_ url: URL) -> Probe? {
        guard let files = try? DiscFiles(disc(url)) else { return nil }
        let idCap = 64
        let titleCap = 512
        var id = [CChar](repeating: 0, count: idCap)
        var title = [CChar](repeating: 0, count: titleCap)
        var encrypted = false
        let status = files.withFbFiles { list, _ in
            fb_kumquat_probe(list, &id, idCap, &title, titleCap, &encrypted)
        }
        guard status == FB_OK else { return nil }
        return Probe(gameID: String(cString: id), title: String(cString: title), encrypted: encrypted)
    }

    /// An snprintf-style string call, read into a Swift string.
    private static func string(_ call: (UnsafeMutablePointer<CChar>?, Int) -> Int) -> String {
        let n = call(nil, 0)
        guard n > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: n + 1)
        _ = buf.withUnsafeMutableBufferPointer { call($0.baseAddress, $0.count) }
        return String(cString: buf)
    }

    /// The host folder that is `ms0:/`, or nil for no stick. A power-on setting: before the
    /// first frame it applies at once, after that at the next reset. The folder must exist.
    func setMemstick(_ folder: URL?) throws {
        let status: FbStatus
        if let folder {
            status = folder.path(percentEncoded: false).withCString { fb_kumquat_set_memstick(handle, $0) }
        } else {
            status = fb_kumquat_set_memstick(handle, nil)
        }
        try CoreError.check(status)
    }

    /// The game's successful writes to the stick since create (monotonic): when it changes, the
    /// folder has new saves (UI-SPEC §20 backup).
    var memstickWrites: UInt64 {
        fb_kumquat_memstick_writes(handle)
    }

    func reset() throws {
        try CoreError.check(fb_kumquat_reset(handle))
    }

    func runFrame() throws {
        try CoreError.check(fb_kumquat_run_frame(handle))
    }

    var frameSize: (width: Int, height: Int) {
        var w: UInt32 = 0
        var h: UInt32 = 0
        fb_kumquat_frame_size(handle, &w, &h)
        return (Int(w), Int(h))
    }

    var framebuffer: UnsafePointer<UInt8> {
        fb_kumquat_framebuffer(handle)
    }

    func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        fb_kumquat_audio_read(handle, out, maxFrames)
    }

    func setInput(port: Int, mask: InputMask) {
        fb_kumquat_set_input(handle, UInt32(port), mask.rawValue)
    }

    /// Left X, left Y (the nub): -32768...32767, Y positive down. RX/RY are ignored. Holds until
    /// the next call.
    func setAxes(port: Int, _ axes: [Int16]) {
        axes.withUnsafeBufferPointer { fb_kumquat_set_axes(handle, UInt32(port), $0.baseAddress, UInt32($0.count)) }
    }

    /// Always 0: games save to the memory stick.
    var sramSize: Int {
        fb_kumquat_sram_size(handle)
    }

    func readSRAM() -> Data { Data() }

    func writeSRAM(_ data: Data) throws {
        throw CoreError.save
    }

    var sramDirty: Bool { false }

    /// The core's state (`KMQF`), LZ4-compressed behind a 4-byte "FBZ4" mark.
    func saveState() throws -> Data {
        let raw = try takeBuffer({ out, len in fb_kumquat_state_save(handle, out, len) }, free: fb_kumquat_buffer_free)
        return try Self.compress(raw)
    }

    /// Takes a compressed state (or a raw `KMQF` one).
    func loadState(_ data: Data) throws {
        let raw = try Self.decompress(data)
        try withBytes(raw) { ptr, len in try CoreError.check(fb_kumquat_state_load(handle, ptr, len)) }
    }

    static let compressedMark = Data("FBZ4".utf8)

    static func compress(_ raw: Data) throws -> Data {
        let packed = try (raw as NSData).compressed(using: .lz4) as Data
        return compressedMark + packed
    }

    /// A state with the "FBZ4" mark, decompressed; anything else as it is (the core refuses
    /// what isn't a state of its own).
    static func decompress(_ data: Data) throws -> Data {
        guard data.starts(with: compressedMark) else { return data }
        do {
            return try (Data(data.dropFirst(compressedMark.count)) as NSData).decompressed(using: .lz4) as Data
        } catch {
            throw CoreError.state
        }
    }
}
