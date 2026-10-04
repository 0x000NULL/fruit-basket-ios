import Foundation
import Observation
import UIKit

/// Per-game history: last played, play time, play count, and the ROM's SHA-1 (which keys covers
/// and save states).
struct LibraryRecord: Codable, Equatable, Sendable {
    var lastPlayed: Date?
    var playSeconds: TimeInterval = 0
    var playCount = 0
    var sha1: String?
}

/// Accumulates play time across pauses. Pure, so tests can drive it with fixed dates.
struct PlayClock: Equatable, Sendable {
    private(set) var accumulated: TimeInterval = 0
    private var runningSince: Date?

    var isRunning: Bool { runningSince != nil }

    mutating func resume(at now: Date = Date()) {
        if runningSince == nil { runningSince = now }
    }

    mutating func pause(at now: Date = Date()) {
        if let since = runningSince {
            accumulated += max(0, now.timeIntervalSince(since))
            runningSince = nil
        }
    }

    func elapsed(at now: Date = Date()) -> TimeInterval {
        accumulated + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }
}

/// The library's history, a small JSON file in Application Support (not Documents: it isn't
/// the user's data to see in Files). Keyed by the game's Documents-relative path.
@Observable
final class LibraryIndex {
    private(set) var records: [String: LibraryRecord] = [:]
    @ObservationIgnored let url: URL
    @ObservationIgnored let coversFolder: URL

    init(folder: URL? = nil) {
        let base = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "FruitBasket", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appending(path: "library.json")
        coversFolder = base.appending(path: "Covers", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: coversFolder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            records = (try? decoder.decode([String: LibraryRecord].self, from: data)) ?? [:]
        }
    }

    func record(for game: Game) -> LibraryRecord {
        records[game.relativePath] ?? LibraryRecord()
    }

    /// A play session began.
    func markStarted(_ game: Game, sha1: String, at date: Date = Date()) {
        update(game) {
            $0.lastPlayed = date
            $0.playCount += 1
            $0.sha1 = sha1
        }
    }

    /// Adds play time (called with deltas on pause, background and quit).
    func addPlayTime(_ seconds: TimeInterval, to game: Game, at date: Date = Date()) {
        guard seconds > 0 else { return }
        update(game) {
            $0.playSeconds += seconds
            $0.lastPlayed = date
        }
    }

    func remove(_ game: Game) {
        if let sha1 = records[game.relativePath]?.sha1 {
            try? FileManager.default.removeItem(at: coverURL(sha1: sha1))
        }
        records[game.relativePath] = nil
        save()
    }

    // MARK: Covers

    /// A captured title frame (UI-SPEC 3.1: box art if the user has some, else a placeholder;
    /// the first title frame stands in for box art, as the desktop launcher's covers/ does).
    func coverURL(sha1: String) -> URL { coversFolder.appending(path: "\(sha1).png") }

    func cover(for game: Game) -> UIImage? {
        guard let sha1 = record(for: game).sha1 else { return nil }
        return UIImage(contentsOfFile: coverURL(sha1: sha1).path(percentEncoded: false))
    }

    func hasCover(sha1: String) -> Bool {
        FileManager.default.fileExists(atPath: coverURL(sha1: sha1).path(percentEncoded: false))
    }

    func saveCover(_ png: Data, sha1: String) {
        try? png.write(to: coverURL(sha1: sha1), options: .atomic)
        // Bump observers so grids reload the image.
        records = records
    }

    // MARK: Persistence

    private func update(_ game: Game, _ change: (inout LibraryRecord) -> Void) {
        var record = records[game.relativePath] ?? LibraryRecord()
        change(&record)
        records[game.relativePath] = record
        save()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(records) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
