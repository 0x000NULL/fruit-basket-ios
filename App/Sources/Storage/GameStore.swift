import Foundation
import Observation
import UniformTypeIdentifiers

/// A ROM in the app's Documents folder.
struct Game: Identifiable, Hashable, Sendable {
    let fruit: Fruit
    let url: URL

    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
    /// The battery save beside the ROM (UI-SPEC §6): `.sav`, or `.srm` for Mulberry.
    var saveURL: URL { url.deletingPathExtension().appendingPathExtension(fruit.saveExtension) }
    /// Documents-relative path, shown in the Game sheet and used to key the library index:
    /// "Strawberry/games/advance-wars.gba".
    var relativePath: String { "\(fruit.name)/games/\(url.lastPathComponent)" }
}

/// What an import did, for the toast after Add your games.
struct ImportResult: Equatable {
    var imported: [String] = []
    /// File names that weren't GBA/NES games (or zips without one), or failed to copy.
    var skipped: [String] = []
}

/// Documents/<Fruit>/games/ (visible in the Files app), import, and the battery-save files.
@Observable
final class GameStore {
    private(set) var games: [Game] = []
    /// Olive games in CGB mode, from header byte 0x143, read once per scan.
    private(set) var colorGames: Set<URL> = []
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
        colorGames = Set(games.filter { $0.fruit == .olive && GameBoyHeader.isColor(fileAt: $0.url) }.map(\.url))
    }

    /// Game Boy Color game (Olive only).
    func isColor(_ game: Game) -> Bool {
        colorGames.contains(game.url)
    }

    /// Console label for covers and the Game sheet: "GBA", "NES", "GB" or "GBC".
    func systemLabel(_ game: Game) -> String {
        game.fruit == .olive && isColor(game) ? "GBC" : game.fruit.system
    }

    /// Types the importer accepts: .gba, .nes, .gb, .gbc, .zip (UI-SPEC 6), plus generic data because
    /// ROM extensions often have no registered UTType.
    static var importTypes: [UTType] {
        Fruit.allCases.flatMap(\.romExtensions).compactMap { UTType(filenameExtension: $0) } + [.zip, .data]
    }

    /// Copies picked files into the matching fruit's games/ folder, by extension. A .zip is
    /// unpacked app-side and its first ROM entry (.gba/.nes/.sfc/.smc) imported (UI-SPEC 6). A clashing name
    /// gets " 2", " 3"... Anything else is skipped and reported.
    @discardableResult
    func importFiles(_ urls: [URL]) -> ImportResult {
        var result = ImportResult()
        for src in urls {
            let scoped = src.startAccessingSecurityScopedResource()
            defer { if scoped { src.stopAccessingSecurityScopedResource() } }
            do {
                if src.pathExtension.lowercased() == "zip" {
                    if let name = try importZip(src) { result.imported.append(name) } else { result.skipped.append(src.lastPathComponent) }
                } else if let fruit = Fruit.forExtension(src.pathExtension) {
                    let dest = uniqueDestination(for: src.lastPathComponent, in: gamesFolder(fruit))
                    try fm.copyItem(at: src, to: dest)
                    result.imported.append(dest.lastPathComponent)
                } else {
                    result.skipped.append(src.lastPathComponent)
                }
            } catch {
                result.skipped.append(src.lastPathComponent)
            }
        }
        rescan()
        return result
    }

    /// The first ROM entry of a zip (macOS resource forks skipped), written under its own
    /// file name. Returns nil when the zip holds no game.
    private func importZip(_ src: URL) throws -> String? {
        let zip = try ZipReader(data: Data(contentsOf: src, options: .mappedIfSafe))
        guard let entry = zip.entries.first(where: { entry in
            !entry.isDirectory && !entry.name.hasPrefix("__MACOSX/") && !entry.fileName.hasPrefix("._")
                && Fruit.forExtension((entry.fileName as NSString).pathExtension) != nil
        }), let fruit = Fruit.forExtension((entry.fileName as NSString).pathExtension) else { return nil }
        let dest = uniqueDestination(for: entry.fileName, in: gamesFolder(fruit))
        try zip.extract(entry).write(to: dest, options: .atomic)
        return dest.lastPathComponent
    }

    /// Deletes a game; with `alsoSaves`, its `.sav` and save states too (UI-SPEC 3.2 Remove).
    func remove(_ game: Game, alsoSaves: Bool, statesFolder: URL? = nil) {
        try? fm.removeItem(at: game.url)
        if alsoSaves {
            try? fm.removeItem(at: game.saveURL)
            if let statesFolder { try? fm.removeItem(at: statesFolder) }
        }
        rescan()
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
