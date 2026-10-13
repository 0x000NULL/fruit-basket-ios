import FBCore
import Foundation

/// A Neo Geo game's files, opened for one `fb_durian_create_files` or core-less call (CORE-ABI
/// v1.4): every read happens inside that call and nothing is kept, so this object only has to
/// outlive the call. `files[0]` is the game; the rest are parent candidates (UI-SPEC §18).
final class DurianFiles {
    let urls: [URL]
    private let opened: [OpenDiscFile]

    init(_ urls: [URL]) throws {
        self.urls = urls
        opened = try urls.map { try OpenDiscFile(url: $0) }
    }

    /// Calls `body` with the FbFile array; the names and the array live for the call only.
    func withFbFiles<R>(_ body: (UnsafePointer<FbFile>, Int) throws -> R) rethrows -> R {
        let names = urls.map { strdup($0.lastPathComponent) }
        defer { names.forEach { free($0) } }
        let files = zip(opened, names).map { file, name in
            FbFile(name: UnsafePointer(name), size: file.size,
                   ctx: Unmanaged.passUnretained(file).toOpaque(), read: durianRead)
        }
        return try files.withUnsafeBufferPointer { try body($0.baseAddress!, $0.count) }
    }
}

/// The FbFile read callback for `DurianFiles`: pread on the file's descriptor, the bytes read or
/// -1 on an I/O error (a damaged file to the core, never a crash).
private let durianRead: @convention(c) (UnsafeMutableRawPointer?, UInt64, UnsafeMutablePointer<UInt8>?, Int) -> Int64 = { ctx, offset, buf, len in
    guard let ctx, let buf else { return -1 }
    let file = Unmanaged<OpenDiscFile>.fromOpaque(ctx).takeUnretainedValue()
    var done = 0
    while done < len {
        let n = pread(file.fd, buf + done, len - done, off_t(offset) + off_t(done))
        if n < 0 {
            if errno == EINTR { continue }
            return -1
        }
        if n == 0 { break }
        done += n
    }
    return Int64(done)
}

/// Durian's power-on settings for one game (Game sheet › Settings… › Machine; UI-SPEC §18).
/// Defaults: MVS, USA, no free play (2026-10-12).
struct NeoSettings: Equatable, Sendable {
    enum System: UInt32, CaseIterable, Identifiable, Sendable {
        case mvs = 0
        case aes = 1
        var id: UInt32 { rawValue }
        var title: String { self == .mvs ? "MVS (arcade)" : "AES (home)" }
    }

    enum Region: UInt32, CaseIterable, Identifiable, Sendable {
        case japan = 0
        case usa = 1
        case europe = 2
        var id: UInt32 { rawValue }
        var title: String {
            switch self {
            case .japan: "Japan"
            case .usa: "USA"
            case .europe: "Europe"
            }
        }
    }

    var system: System = .mvs
    var region: Region = .usa
    var freePlay = false

    static func systemKey(_ game: Game) -> String { "neoSystem.\(game.relativePath)" }
    static func regionKey(_ game: Game) -> String { "neoRegion.\(game.relativePath)" }
    static func freePlayKey(_ game: Game) -> String { "neoFreePlay.\(game.relativePath)" }

    static func load(for game: Game, defaults: UserDefaults = .standard) -> NeoSettings {
        var s = NeoSettings()
        if let v = defaults.object(forKey: systemKey(game)) as? Int, let system = System(rawValue: UInt32(v)) { s.system = system }
        if let v = defaults.object(forKey: regionKey(game)) as? Int, let region = Region(rawValue: UInt32(v)) { s.region = region }
        s.freePlay = defaults.bool(forKey: freePlayKey(game))
        return s
    }
}

/// Neo Geo sets in the Library (UI-SPEC §18): which zips are sets, each zip's set name and the
/// parent a clone needs (from the central directory only), and each game's `game_id`, which
/// keys its save and states.
enum DurianLibrary {
    /// The BIOS set: never imported or listed. Durian has an HLE BIOS only.
    static let biosZip = "neogeo.zip"

    /// A zip whose members include a P-ROM chip name (`*.p1`, `*.sp2`, `*.ep1`, `*-p1.*`) is a
    /// Neo Geo set (durian docs/ffi-v1.4.md, "Telling a Neo Geo zip from another fruit's").
    static func isNeoGeoSet(memberNames: [String]) -> Bool {
        memberNames.contains { name in
            let n = (name as NSString).lastPathComponent.lowercased()
            return n.hasSuffix(".p1") || n.hasSuffix(".sp2") || n.hasSuffix(".ep1") || n.contains("-p1.")
        }
    }

    static func isBIOS(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased() == biosZip
    }

    // MARK: game_id

    private static func gameIDKey(_ game: Game) -> String { "durianGameID.\(game.relativePath)" }

    /// The game_id seen at the game's last boot ("mslug"), nil before its first.
    static func gameID(for game: Game, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: gameIDKey(game))
    }

    static func setGameID(_ id: String, for game: Game, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: gameIDKey(game))
    }

    // MARK: Set names (core-less, central directory only)

    /// The canonical set name a zip holds ("durianhello"), "" for an unknown set.
    static func setName(_ url: URL) -> String {
        string(url) { fb_durian_set_name($0, $1, $2) }
    }

    /// The parent set a clone zip needs ("durianhello"), "" when it needs none.
    static func parentSet(_ url: URL) -> String {
        string(url) { fb_durian_parent_set($0, $1, $2) }
    }

    private static func string(_ url: URL, _ call: (UnsafePointer<FbFile>, UnsafeMutablePointer<CChar>?, Int) -> Int) -> String {
        guard url.pathExtension.lowercased() == "zip", let files = try? DurianFiles([url]) else { return "" }
        return files.withFbFiles { list, _ in
            let n = call(list, nil, 0)
            guard n > 0 else { return "" }
            var buf = [CChar](repeating: 0, count: n + 1)
            _ = buf.withUnsafeMutableBufferPointer { call(list, $0.baseAddress, $0.count) }
            return String(cString: buf)
        }
    }

    // MARK: Parents

    /// The other Neo Geo zips beside a game, by set name.
    static func siblingSets(of game: Game, store: GameStore) -> [(url: URL, set: String)] {
        store.games
            .filter { $0.fruit == .durian && $0.url != game.url && $0.url.pathExtension.lowercased() == "zip" }
            .map { ($0.url, setName($0.url)) }
    }

    /// The parent set a clone needs but the Library lacks ("mslug"), nil when nothing is missing.
    static func missingParent(of game: Game, store: GameStore) -> String? {
        let parent = parentSet(game.url)
        guard !parent.isEmpty else { return nil }
        return siblingSets(of: game, store: store).contains { $0.set == parent } ? nil : parent
    }

    /// What `create_files` gets: the game, then the zip holding its parent set if there is one,
    /// then every other Neo Geo zip as a fallback (unused candidates cost only their central
    /// directories, v1.4).
    static func files(for game: Game, store: GameStore) -> [URL] {
        guard game.url.pathExtension.lowercased() == "zip" else { return [game.url] }
        let parent = parentSet(game.url)
        guard !parent.isEmpty else { return [game.url] }
        let siblings = siblingSets(of: game, store: store)
        let named = siblings.filter { $0.set == parent }.map(\.url)
        let others = siblings.filter { $0.set != parent }.map(\.url)
        return [game.url] + named + others
    }

    /// A game_id as a folder name under States/Durian ([a-z0-9_-], so it's already one).
    static func statesKey(_ gameID: String) -> String {
        String(gameID.map { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" ? $0 : "_" })
    }
}
