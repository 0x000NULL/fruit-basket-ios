import Darwin
import FBCore
import Foundation

// Fig (PlayStation) games on disk (UI-SPEC §14):
//
//     Fig/games/<Title>/            one disc: a cue plus the files it names, or one .iso/.bin
//     Fig/games/<Title>/Disc 1/...  several discs: subfolders named "Disc N", sorted by N
//     Fig/games/<Title>/<x>.m3u     or a playlist of cues/images, relative to the folder (wins)
//     Fig/games/<name>.exe          a PS-X EXE (homebrew), booted from memory
//     Fig/games/<Title>.mcd         memory card 1, beside the game, shared by all its discs
//
// The app never parses a disc; it only reads a cue's FILE lines to know which files belong to
// it, and hands the files to the core through CORE-ABI v1.3 FbFile read callbacks.

/// The FILE lines of a cue sheet (CDRWIN): the file names, in order, as the cue writes them.
enum CueSheet {
    /// `FILE "name with spaces.bin" BINARY` or `FILE name.bin BINARY`. Directories in a name
    /// are dropped (both `/` and `\` separators); the files sit beside the cue.
    static func fileNames(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { raw -> String? in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.count > 5, line.prefix(5).uppercased() == "FILE " else { return nil }
            let rest = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            let name: Substring
            if rest.first == "\"" {
                let body = rest.dropFirst()
                guard let end = body.firstIndex(of: "\"") else { return nil }
                name = body[..<end]
            } else {
                name = rest.split(separator: " ", maxSplits: 1).first ?? ""
            }
            let leaf = name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
            return leaf.isEmpty ? nil : leaf
        }
    }

    static func fileNames(at url: URL) -> [String]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        return fileNames(text)
    }
}

/// One file of a disc, under the name the core should see (the cue's spelling for files a cue
/// names, so its FILE lines match exactly).
struct DiscFileRef: Equatable, Sendable {
    let name: String
    let url: URL
}

/// One disc of a game: its label for the picker and its files.
struct Disc: Equatable, Sendable {
    let label: String
    let files: [DiscFileRef]
}

/// A PS1 game's discs, read from its folder.
struct DiscSet: Equatable, Sendable {
    let discs: [Disc]

    static let discExtensions: Set<String> = ["cue", "bin", "iso"]

    /// The discs in `folder`, or why there are none ("Quest.cue: missing Quest (Track 2).bin").
    static func load(folder: URL) -> Result<DiscSet, DiscError> {
        let fm = FileManager.default
        let entries = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                     options: .skipsHiddenFiles)) ?? [])
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        func isDirectory(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }

        // 1. A playlist wins.
        if let m3u = entries.first(where: { $0.pathExtension.lowercased() == "m3u" && !isDirectory($0) }) {
            guard let text = try? String(contentsOf: m3u, encoding: .utf8) else { return .failure(.unreadable(m3u.lastPathComponent)) }
            var discs: [Disc] = []
            for raw in text.split(whereSeparator: \.isNewline) {
                let line = raw.trimmingCharacters(in: .whitespaces)
                guard !line.isEmpty, !line.hasPrefix("#") else { continue }
                let path = line.replacingOccurrences(of: "\\", with: "/")
                let url = folder.appending(path: path)
                switch disc(image: url, label: url.deletingPathExtension().lastPathComponent) {
                case .success(let d): discs.append(d)
                case .failure(let e): return .failure(e)
                }
            }
            return discs.isEmpty ? .failure(.noDisc) : .success(DiscSet(discs: discs))
        }

        // 2. "Disc N" subfolders, sorted by N.
        let numbered = entries.filter(isDirectory).compactMap { url -> (Int, URL)? in
            discNumber(url.lastPathComponent).map { ($0, url) }
        }.sorted { $0.0 < $1.0 }
        if !numbered.isEmpty {
            var discs: [Disc] = []
            for (_, sub) in numbered {
                switch disc(in: sub, label: sub.lastPathComponent) {
                case .success(let d): discs.append(d)
                case .failure(let e): return .failure(e)
                }
            }
            return .success(DiscSet(discs: discs))
        }

        // 3. The folder itself is the disc.
        return disc(in: folder, label: folder.lastPathComponent).map { DiscSet(discs: [$0]) }
    }

    /// "Disc 2", "disc2", "Game (Disc 3)" → the number.
    static func discNumber(_ name: String) -> Int? {
        let lower = name.lowercased()
        guard let range = lower.range(of: "disc") else { return nil }
        let digits = lower[range.upperBound...].drop { $0 == " " || $0 == "_" || $0 == "-" }.prefix { $0.isNumber }
        return Int(digits)
    }

    /// The disc in one directory: its cue and the files it names, or a lone .iso/.bin.
    private static func disc(in dir: URL, label: String) -> Result<Disc, DiscError> {
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil,
                                                                   options: .skipsHiddenFiles)) ?? [])
            .filter { discExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        if let cue = files.first(where: { $0.pathExtension.lowercased() == "cue" }) {
            return disc(image: cue, label: label)
        }
        guard files.count == 1 else { return .failure(files.isEmpty ? .noDisc : .ambiguous(dir.lastPathComponent)) }
        return .success(Disc(label: label, files: [DiscFileRef(name: files[0].lastPathComponent, url: files[0])]))
    }

    /// The disc a cue (with the files it names, matched case-insensitively beside it) or a lone
    /// .iso/.bin makes.
    static func disc(image: URL, label: String) -> Result<Disc, DiscError> {
        let fm = FileManager.default
        guard fm.fileExists(atPath: image.path(percentEncoded: false)) else { return .failure(.missing(image.lastPathComponent, cue: nil)) }
        guard image.pathExtension.lowercased() == "cue" else {
            return .success(Disc(label: label, files: [DiscFileRef(name: image.lastPathComponent, url: image)]))
        }
        guard let names = CueSheet.fileNames(at: image), !names.isEmpty else { return .failure(.unreadable(image.lastPathComponent)) }
        let dir = image.deletingLastPathComponent()
        let beside = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        var refs = [DiscFileRef(name: image.lastPathComponent, url: image)]
        for name in names {
            guard let match = beside.first(where: { $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }) else {
                return .failure(.missing(name, cue: image.lastPathComponent))
            }
            if !refs.contains(where: { $0.url == match }) { refs.append(DiscFileRef(name: name, url: match)) }
        }
        return .success(Disc(label: label, files: refs))
    }
}

/// Why a folder holds no playable disc. The description is what the import result shows.
enum DiscError: LocalizedError, Equatable, CustomStringConvertible {
    case noDisc
    case missing(String, cue: String?)
    case unreadable(String)
    case ambiguous(String)

    var description: String {
        switch self {
        case .noDisc: "no disc image"
        case .missing(let name, let cue?): "\(cue): missing \(name)"
        case .missing(let name, nil): "missing \(name)"
        case .unreadable(let name): "\(name) can't be read"
        case .ambiguous(let name): "\(name): several images and no cue"
        }
    }

    /// "Can't open this game" shows the reason.
    var errorDescription: String? { description }
}

/// One open file, served to the core by `discRead` (pread, so there's no seek state: the core
/// may read any range in any order, CORE-ABI v1.3 §4).
final class OpenDiscFile {
    let fd: Int32
    let size: UInt64

    init(url: URL) throws {
        let fd = open(url.path(percentEncoded: false), O_RDONLY)
        guard fd >= 0 else { throw CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: url.path]) }
        var st = stat()
        guard fstat(fd, &st) == 0 else {
            close(fd)
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        self.fd = fd
        size = UInt64(st.st_size)
    }

    deinit {
        close(fd)
    }
}

/// The FbFile read callback: `ctx` is an unretained `OpenDiscFile` (its `DiscFiles` keeps it
/// alive). Returns the bytes read (fewer only at the end of the file) or -1 on an I/O error.
/// Called only on the emulation thread, from inside a fb_fig_ call.
private let discRead: @convention(c) (UnsafeMutableRawPointer?, UInt64, UnsafeMutablePointer<UInt8>?, Int) -> Int64 = { ctx, offset, buf, len in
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

/// A disc's files, opened and ready to hand to the core. The core may read them until it is
/// destroyed or a `set_disc` that replaces this disc returns, so whoever passes `fbFiles` to the
/// core keeps this object alive at least that long (`FigCore` does).
final class DiscFiles {
    let disc: Disc
    private let opened: [OpenDiscFile]

    init(_ disc: Disc) throws {
        self.disc = disc
        opened = try disc.files.map { try OpenDiscFile(url: $0.url) }
    }

    /// Calls `body` with the FbFile array. The names (and the array) only need to live for the
    /// call that takes them; the core copies the names.
    func withFbFiles<R>(_ body: (UnsafePointer<FbFile>, Int) throws -> R) rethrows -> R {
        let names = disc.files.map { strdup($0.name) }
        defer { names.forEach { free($0) } }
        let files = zip(opened, names).map { file, name in
            FbFile(name: UnsafePointer(name), size: file.size,
                   ctx: Unmanaged.passUnretained(file).toOpaque(), read: discRead)
        }
        return try files.withUnsafeBufferPointer { try body($0.baseAddress!, $0.count) }
    }
}

/// Per-game disc choices kept in UserDefaults, keyed by the game's relative path: the current
/// disc, and each disc's `disc_id` once seen (states and covers are keyed on disc_id).
enum FigLibrary {
    static func currentDisc(_ game: Game, defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: "figDisc.\(game.relativePath)")
    }

    static func setCurrentDisc(_ index: Int, for game: Game, defaults: UserDefaults = .standard) {
        defaults.set(index, forKey: "figDisc.\(game.relativePath)")
    }

    static func discID(_ game: Game, disc: Int, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: "figDiscID.\(game.relativePath).\(disc)")
    }

    static func setDiscID(_ id: String, for game: Game, disc: Int, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: "figDiscID.\(game.relativePath).\(disc)")
    }

    /// Every disc_id seen for a game (Remove deletes each one's states).
    static func allDiscIDs(_ game: Game, defaults: UserDefaults = .standard) -> [String] {
        let prefix = "figDiscID.\(game.relativePath)."
        return defaults.dictionaryRepresentation().compactMap { key, value in
            key.hasPrefix(prefix) ? value as? String : nil
        }
    }

    /// The id a disc is keyed on: its disc_id, or for a disc without SYSTEM.CNF (disc_id "")
    /// the game's title and disc number, which stay put as long as the folder does.
    static func discKey(_ discID: String, game: Game, disc: Int) -> String {
        discID.isEmpty ? "\(game.title).disc\(disc + 1)" : discID
    }

    /// A disc_id as a folder name under States/Fig: "SCUS_941.63" stays as it is; anything
    /// that isn't a letter, digit, '.', '_' or '-' becomes '_'.
    static func statesKey(_ discID: String) -> String {
        String(discID.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" ? $0 : "_" })
    }

    /// The state store key for a game in the launcher (Game sheet, Remove): the current disc's
    /// id for a disc game, else the game key.
    static func statesKey(for game: Game, record: LibraryRecord) -> String? {
        guard game.fruit == .fig, game.isFolder else { return record.sha1 }
        return discID(game, disc: currentDisc(game)).map(statesKey) ?? record.sha1
    }
}
