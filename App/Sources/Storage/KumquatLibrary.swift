import Foundation
import os

// Kumquat (PlayStation Portable) on disk (UI-SPEC §20):
//
//     Kumquat/games/<Title>.iso|.cso|.chd   UMD images, read through FbFile while the game runs
//     Kumquat/games/<Title>.pbp|.elf        homebrew, booted from memory
//     Kumquat/ms0/                          the memory stick: one folder for every PSP game
//     Kumquat/ms0-backup/PSP/SAVEDATA/      the last complete copy of each save folder
//
// There's no .sav. States, covers and play time key on the probe's game_id.

/// Kumquat's per-file facts (the core-less probe, remembered) and its memory stick.
enum KumquatLibrary {
    /// UMD images boot through `create_disc`; everything else (.pbp, .elf) from memory.
    static let imageExtensions: Set<String> = ["iso", "cso", "chd"]

    static func isImage(_ url: URL) -> Bool {
        imageExtensions.contains(url.pathExtension.lowercased())
    }

    /// `Documents/Kumquat/ms0`: the folder that is `ms0:/` for every PSP game.
    static func stick(documents: URL) -> URL {
        documents.appending(path: Fruit.kumquat.name, directoryHint: .isDirectory)
            .appending(path: "ms0", directoryHint: .isDirectory)
    }

    /// `Documents/Kumquat/ms0-backup`: the settled copy of each save folder.
    static func stickBackup(documents: URL) -> URL {
        documents.appending(path: Fruit.kumquat.name, directoryHint: .isDirectory)
            .appending(path: "ms0-backup", directoryHint: .isDirectory)
    }

    /// Makes the stick (and its PSP/SAVEDATA, as a formatted stick has) if it isn't there yet.
    static func makeStick(documents: URL) {
        let saves = stick(documents: documents).appending(path: "PSP/SAVEDATA", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: saves, withIntermediateDirectories: true)
    }

    // MARK: The probe, remembered

    private struct Cached: Codable {
        var size: Int
        var modified: Date
        var probe: KumquatCore.Probe
    }

    private static func cacheKey(_ game: Game) -> String { "kumquatProbe.\(game.relativePath)" }

    /// The probe's facts for a game's file (game_id, title, encrypted), run once per file and
    /// remembered by path, size and modification date. nil when Kumquat refuses the file.
    static func probe(_ game: Game, defaults: UserDefaults = .standard) -> KumquatCore.Probe? {
        guard let values = try? game.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize, let modified = values.contentModificationDate else { return nil }
        if let data = defaults.data(forKey: cacheKey(game)),
           let cached = try? JSONDecoder().decode(Cached.self, from: data),
           cached.size == size, cached.modified == modified {
            return cached.probe
        }
        guard let probe = KumquatCore.probe(game.url) else { return nil }
        if let data = try? JSONEncoder().encode(Cached(size: size, modified: modified, probe: probe)) {
            defaults.set(data, forKey: cacheKey(game))
        }
        return probe
    }

    /// Forgets a removed game's probe.
    static func forget(_ game: Game, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: cacheKey(game))
    }

    /// An imported `EBOOT.PBP`'s new name: its title, with characters a file name can't hold
    /// replaced by spaces. nil keeps the name (not an EBOOT, or no title).
    static func ebootName(for url: URL, probe: KumquatCore.Probe?) -> String? {
        guard url.lastPathComponent.caseInsensitiveCompare("EBOOT.PBP") == .orderedSame else { return nil }
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let title = (probe?.title ?? "").unicodeScalars.map { bad.contains($0) ? " " : String($0) }.joined()
            .trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : "\(title).pbp"
    }
}

/// The memory-stick backup (UI-SPEC §20). Each second the session hands it the core's
/// `memstick_writes`; once the count has changed and then held still for a tick (the game
/// finished saving), it copies every save folder that changed since the last backup to
/// `ms0-backup`. Runs on the emulation thread between frames (CORE-ABI v1.6: the folder is quiet
/// only between calls), so it's not thread-safe.
final class StickBackup {
    let stick: URL
    let backup: URL
    private var lastSeen: UInt64 = 0
    private var backedUp: UInt64 = 0
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "stick")

    init(stick: URL, backup: URL) {
        self.stick = stick
        self.backup = backup
    }

    /// Call once a second with the write count. Returns true when it backed up.
    @discardableResult
    func tick(writes: UInt64) -> Bool {
        defer { lastSeen = writes }
        guard writes != backedUp, writes == lastSeen else { return false }
        backedUp = writes
        backUpChangedSaves()
        return true
    }

    /// Quit: backs up whatever the game wrote this session, settled or not (the player chose to
    /// stop, from Pause, so the game isn't mid-save).
    func settle(writes: UInt64) {
        guard writes != backedUp else { return }
        backedUp = writes
        lastSeen = writes
        backUpChangedSaves()
    }

    /// Copies each `PSP/SAVEDATA/<save>/` whose files differ (names, sizes or dates) from its
    /// copy in the backup. A save the game deleted keeps its last copy.
    func backUpChangedSaves() {
        let fm = FileManager.default
        let from = stick.appending(path: "PSP/SAVEDATA", directoryHint: .isDirectory)
        let to = backup.appending(path: "PSP/SAVEDATA", directoryHint: .isDirectory)
        guard let saves = try? fm.contentsOfDirectory(at: from, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for save in saves where (try? save.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let copy = to.appending(path: save.lastPathComponent, directoryHint: .isDirectory)
            guard Self.fingerprint(save) != Self.fingerprint(copy) else { continue }
            do {
                try fm.createDirectory(at: to, withIntermediateDirectories: true)
                let staging = to.appending(path: ".\(save.lastPathComponent).partial", directoryHint: .isDirectory)
                try? fm.removeItem(at: staging)
                try fm.copyItem(at: save, to: staging)
                try? fm.removeItem(at: copy)
                try fm.moveItem(at: staging, to: copy)
            } catch {
                log.error("backing up \(save.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// A folder's files as name, size and modification time (a copy keeps the dates), or empty
    /// when it doesn't exist.
    static func fingerprint(_ folder: URL) -> [String] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else { return [] }
        return files.compactMap { file -> String? in
            guard let v = try? file.resourceValues(forKeys: Set(keys)), v.isDirectory != true else { return nil }
            let time = v.contentModificationDate?.timeIntervalSince1970 ?? 0
            return "\(file.lastPathComponent)|\(v.fileSize ?? -1)|\(Int(time))"
        }
        .sorted()
    }
}
