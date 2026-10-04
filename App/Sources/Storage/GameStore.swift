import Foundation
import Observation
import UniformTypeIdentifiers

/// A ROM in the app's Documents folder.
struct Game: Identifiable, Hashable, Sendable {
    let fruit: Fruit
    let url: URL

    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
    /// `.sav` beside the ROM (UI-SPEC §6).
    var saveURL: URL { url.deletingPathExtension().appendingPathExtension("sav") }
}

/// Documents/<Fruit>/games/ (visible in the Files app), import, and the battery-save files.
@Observable
final class GameStore {
    private(set) var games: [Game] = []
    private let fm = FileManager.default
    let documents: URL

    init(documents: URL? = nil) {
        self.documents = documents ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        for fruit in Fruit.allCases {
            try? fm.createDirectory(at: gamesFolder(fruit), withIntermediateDirectories: true)
        }
        rescan()
    }

    func gamesFolder(_ fruit: Fruit) -> URL {
        documents.appending(path: fruit.name, directoryHint: .isDirectory)
            .appending(path: "games", directoryHint: .isDirectory)
    }

    /// Picks up files dropped in through the Files app too (call on scenePhase == .active).
    func rescan() {
        games = Fruit.allCases.flatMap { fruit -> [Game] in
            let urls = (try? fm.contentsOfDirectory(at: gamesFolder(fruit), includingPropertiesForKeys: nil)) ?? []
            return urls
                .filter { fruit.romExtensions.contains($0.pathExtension.lowercased()) }
                .map { Game(fruit: fruit, url: $0) }
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Types the importer accepts. Zips are UI-SPEC §6 but come with M4.
    static var importTypes: [UTType] {
        Fruit.allCases.flatMap(\.romExtensions).compactMap { UTType(filenameExtension: $0) } + [.data]
    }

    /// Copies picked files into the matching fruit's games/ folder (by extension). Returns how
    /// many were imported; files with an unknown extension are skipped.
    @discardableResult
    func importFiles(_ urls: [URL]) -> Int {
        var imported = 0
        for src in urls {
            guard let fruit = Fruit.forExtension(src.pathExtension) else { continue }
            let scoped = src.startAccessingSecurityScopedResource()
            defer { if scoped { src.stopAccessingSecurityScopedResource() } }
            let dest = uniqueDestination(for: src.lastPathComponent, in: gamesFolder(fruit))
            do {
                try fm.copyItem(at: src, to: dest)
                imported += 1
            } catch {
                continue
            }
        }
        rescan()
        return imported
    }

    private func uniqueDestination(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appending(path: name)
        var n = 2
        while fm.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = folder.appending(path: "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }

    // MARK: Battery saves

    func loadSave(for game: Game) -> Data? {
        try? Data(contentsOf: game.saveURL)
    }

    /// Atomic write (temp + rename), so a crash mid-write never leaves half a save.
    func writeSave(_ data: Data, for game: Game) throws {
        try data.write(to: game.saveURL, options: .atomic)
    }
}
