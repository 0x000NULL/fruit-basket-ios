import Foundation
import Observation
import UniformTypeIdentifiers

/// A ROM in the app's Documents folder, or a PS1 game's folder (UI-SPEC §14).
struct Game: Identifiable, Hashable, Sendable {
    let fruit: Fruit
    let url: URL

    var id: URL { url }
    /// A folder game (a PS1 disc set), not a single ROM file.
    var isFolder: Bool { url.hasDirectoryPath }
    /// The file name without its extension; a folder's whole name (it may contain dots).
    var title: String { isFolder ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent }
    /// The battery save beside the ROM (UI-SPEC §6): `.sav`, `.srm` for Mulberry, `.mcd` (memory
    /// card 1) for Fig, beside the game folder: `Fig/games/<Title>.mcd`.
    var saveURL: URL {
        // Durian: the set's game_id once known, so it's the desktop's "<set>.sav" (UI-SPEC §18).
        // Starfruit: the cartridge's game_id, the desktop's save stem (UI-SPEC §21).
        let name = switch fruit {
        case .durian: DurianLibrary.gameID(for: self) ?? title
        case .starfruit: StarfruitLibrary.key(for: self)
        default: title
        }
        return url.deletingLastPathComponent().appending(path: "\(name).\(fruit.saveExtension)")
    }
    /// Documents-relative path, shown in the Game sheet and used to key the library index:
    /// "Strawberry/games/advance-wars.gba".
    var relativePath: String { "\(fruit.name)/games/\(url.lastPathComponent)" }
    /// Cherry's one-generation backup beside the save: `<Title>.sav.bak` (UI-SPEC §17).
    var saveBackupURL: URL { saveURL.appendingPathExtension("bak") }
    /// A Cherry `.gg` file: the core makes it a Game Gear (UI-SPEC §17).
    var isGameGear: Bool { fruit == .cherry && url.pathExtension.lowercased() == "gg" }
    /// State-slot thumbnail aspect: the fruit's, except a Game Gear's 10:9.
    var slotAspect: CGFloat { isGameGear ? 160.0 / 144.0 : fruit.slotAspect }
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
        // The PSP memory stick, shared by every Kumquat game (UI-SPEC §20).
        KumquatLibrary.makeStick(documents: self.documents)
        rescan()
    }

    func gamesFolder(_ fruit: Fruit) -> URL {
        documents.appending(path: fruit.name, directoryHint: .isDirectory)
            .appending(path: "games", directoryHint: .isDirectory)
    }

    /// Picks up files dropped in through the Files app too (call on scenePhase == .active).
    /// Fig also lists the folders that hold a playable disc set (UI-SPEC §14).
    func rescan() {
        games = Fruit.allCases.flatMap { fruit -> [Game] in
            let urls = (try? fm.contentsOfDirectory(at: gamesFolder(fruit), includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: .skipsHiddenFiles)) ?? []
            return urls.compactMap { url -> Game? in
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    guard fruit == .fig else { return nil }
                    let folder = gamesFolder(fruit).appending(path: url.lastPathComponent, directoryHint: .isDirectory)
                    guard case .success = DiscSet.load(folder: folder) else { return nil }
                    return Game(fruit: fruit, url: folder)
                }
                let ext = url.pathExtension.lowercased()
                // Durian lists its zip sets too, never the BIOS set (UI-SPEC §18).
                if fruit == .durian, ext == "zip" { return DurianLibrary.isBIOS(url) ? nil : Game(fruit: fruit, url: url) }
                return fruit.romExtensions.contains(ext) ? Game(fruit: fruit, url: url) : nil
            }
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
        if game.fruit == .cherry { return game.isGameGear ? "GG" : "SMS" }
        return game.fruit == .olive && isColor(game) ? "GBC" : game.fruit.system
    }

    /// Types the importer accepts: .gba, .nes, .gb, .gbc, .zip (UI-SPEC 6), PS1 disc images and
    /// game folders (UI-SPEC §14), plus generic data because ROM extensions often have no
    /// registered UTType.
    static var importTypes: [UTType] {
        (Fruit.allCases.flatMap(\.romExtensions) + DiscSet.discExtensions.sorted()).compactMap { UTType(filenameExtension: $0) }
            + [.zip, .folder, .data]
    }

    /// Copies picked files into the matching fruit's games/ folder, by extension. A .zip is
    /// unpacked app-side and its first ROM entry (.gba/.nes/.sfc/.smc) imported (UI-SPEC 6). A clashing name
    /// gets " 2", " 3"... Anything else is skipped and reported.
    ///
    /// PS1 (UI-SPEC §14): picked .cue files take the files their FILE lines name into a folder
    /// named after the cue; a lone .iso or .bin gets its own folder; a picked folder or a zip
    /// holding disc images is copied whole. A cue missing one of its files is skipped whole and
    /// named in the result ("Quest.cue: missing Quest (Track 2).bin").
    @discardableResult
    func importFiles(_ urls: [URL]) -> ImportResult {
        var result = ImportResult()
        let scoped = urls.map { $0.startAccessingSecurityScopedResource() }
        defer { for (url, s) in zip(urls, scoped) where s { url.stopAccessingSecurityScopedResource() } }
        var rest = importDiscFiles(urls, into: &result)
        rest.removeAll { src in
            guard (try? src.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return false }
            importDiscFolder(src, into: &result)
            return true
        }
        for src in rest {
            do {
                if src.pathExtension.lowercased() == "zip" {
                    // Entries are unpacked in memory; refuse a zip that could get the app killed.
                    let size = (try? src.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    if size > Self.maxZipBytes {
                        result.skipped.append("\(src.lastPathComponent): too big to unpack here (over 1.5 GB). Unzip it in Files, then add the folder.")
                        continue
                    }
                    if try importNeoGeoZip(src, into: &result) { continue }
                    if try importKumquatZip(src, into: &result) { continue }
                    if try importDiscZip(src, into: &result) { continue }
                    if let name = try importZip(src) { result.imported.append(name) } else { result.skipped.append(src.lastPathComponent) }
                } else if Fruit.forExtension(src.pathExtension) == .kumquat {
                    importKumquat(src, into: &result)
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
    func remove(_ game: Game, alsoSaves: Bool, statesFolders: [URL] = []) {
        // Named before the ROM goes: a Starfruit save is named by the game_id read from it.
        let saves = [game.saveURL, game.saveBackupURL] + (game.fruit == .starfruit ? [StarfruitLibrary.pakURL(for: game)] : [])
        try? fm.removeItem(at: game.url)
        if alsoSaves {
            for url in saves { try? fm.removeItem(at: url) }
            for folder in statesFolders { try? fm.removeItem(at: folder) }
        }
        rescan()
    }

    /// The largest zip the importer unpacks (entries are extracted in memory).
    static let maxZipBytes = 1_500_000_000

    private func uniqueDestination(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appending(path: name)
        var n = 2
        while fm.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = folder.appending(path: ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }

    // MARK: PS1 imports (UI-SPEC §14)

    /// A new, unused game folder `Fig/games/<name>/` (" 2", " 3"... on a clash).
    private func newFigFolder(_ name: String) -> URL {
        let games = gamesFolder(.fig)
        var candidate = games.appending(path: name, directoryHint: .isDirectory)
        var n = 2
        while fm.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = games.appending(path: "\(name) \(n)", directoryHint: .isDirectory)
            n += 1
        }
        return candidate
    }

    /// Moves a file the app already owns (Documents, Inbox), copies anything else.
    private func place(_ src: URL, at dest: URL) throws {
        if src.standardizedFileURL.path.hasPrefix(documents.standardizedFileURL.path) {
            try fm.moveItem(at: src, to: dest)
        } else {
            try fm.copyItem(at: src, to: dest)
        }
    }

    /// Picked cues (with the picked files they name) and lone .iso/.bin files, each into its own
    /// folder. Returns the picked URLs that weren't disc files.
    private func importDiscFiles(_ urls: [URL], into result: inout ImportResult) -> [URL] {
        let ext = { (url: URL) in url.pathExtension.lowercased() }
        var used = Set<URL>()
        for cue in urls where ext(cue) == "cue" {
            used.insert(cue)
            guard let names = CueSheet.fileNames(at: cue), !names.isEmpty else {
                result.skipped.append(DiscError.unreadable(cue.lastPathComponent).description)
                continue
            }
            var parts: [(name: String, url: URL)] = []
            var missing: String?
            for name in names {
                if let match = urls.first(where: { $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame }) {
                    parts.append((match.lastPathComponent, match))
                    used.insert(match)
                } else if missing == nil {
                    missing = name
                }
            }
            if let missing {
                result.skipped.append(DiscError.missing(missing, cue: cue.lastPathComponent).description)
                continue
            }
            let folder = newFigFolder(cue.deletingPathExtension().lastPathComponent)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                try place(cue, at: folder.appending(path: cue.lastPathComponent))
                for part in parts where part.url != cue {
                    try place(part.url, at: folder.appending(path: part.name))
                }
                result.imported.append(folder.lastPathComponent)
            } catch {
                try? fm.removeItem(at: folder)
                result.skipped.append(cue.lastPathComponent)
            }
        }
        for image in urls where ["iso", "bin"].contains(ext(image)) && !used.contains(image) {
            used.insert(image)
            // A PSP UMD image is Kumquat's; only the probe can tell (UI-SPEC §20).
            if ext(image) == "iso", KumquatCore.probe(image) != nil {
                importKumquat(image, into: &result)
                continue
            }
            let folder = newFigFolder(image.deletingPathExtension().lastPathComponent)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                try place(image, at: folder.appending(path: image.lastPathComponent))
                result.imported.append(folder.lastPathComponent)
            } catch {
                try? fm.removeItem(at: folder)
                result.skipped.append(image.lastPathComponent)
            }
        }
        return urls.filter { !used.contains($0) && ext($0) != "m3u" }
    }

    /// A picked folder: copied whole (with its disc subfolders) if it holds a playable disc set.
    private func importDiscFolder(_ src: URL, into result: inout ImportResult) {
        let srcFolder = src.hasDirectoryPath ? src : src.appending(path: "", directoryHint: .isDirectory)
        if case .failure(let error) = DiscSet.load(folder: srcFolder) {
            result.skipped.append("\(src.lastPathComponent): \(error)")
            return
        }
        let dest = newFigFolder(src.lastPathComponent)
        do {
            try place(src, at: dest)
            result.imported.append(dest.lastPathComponent)
        } catch {
            result.skipped.append(src.lastPathComponent)
        }
    }

    /// A Neo Geo set (a P-ROM member): copied whole into Durian/games, never unpacked; the BIOS
    /// set is skipped (UI-SPEC §18). Returns false for any other zip.
    private func importNeoGeoZip(_ src: URL, into result: inout ImportResult) throws -> Bool {
        let zip = try ZipReader(data: Data(contentsOf: src, options: .mappedIfSafe))
        guard DurianLibrary.isNeoGeoSet(memberNames: zip.entries.map(\.name)) || DurianLibrary.isBIOS(src) else { return false }
        if DurianLibrary.isBIOS(src) {
            result.skipped.append("\(src.lastPathComponent): not needed, Durian has its own BIOS")
            return true
        }
        let dest = uniqueDestination(for: src.lastPathComponent, in: gamesFolder(.durian))
        try place(src, at: dest)
        result.imported.append(dest.lastPathComponent)
        return true
    }

    // MARK: PSP imports (UI-SPEC §20)

    /// One picked PSP file (.iso the probe took, .cso, .chd, .pbp, .elf) into Kumquat/games.
    /// The probe must take it; an `EBOOT.PBP` is renamed to its title; an encrypted game is kept
    /// but named in the result.
    private func importKumquat(_ src: URL, into result: inout ImportResult) {
        guard let probe = KumquatCore.probe(src) else {
            let what = src.pathExtension.lowercased() == "chd" ? "not a PSP disc" : "not a PSP game"
            result.skipped.append("\(src.lastPathComponent): \(what)")
            return
        }
        let name = KumquatLibrary.ebootName(for: src, probe: probe) ?? src.lastPathComponent
        let dest = uniqueDestination(for: name, in: gamesFolder(.kumquat))
        do {
            try place(src, at: dest)
            result.imported.append(probe.encrypted ? "\(dest.lastPathComponent) (encrypted, can't be played)" : dest.lastPathComponent)
        } catch {
            result.skipped.append(src.lastPathComponent)
        }
    }

    /// A zip holding one PSP image or executable (and no PS1 cue or .bin): unpacked into
    /// Kumquat/games if the probe takes it. Returns false for any other zip (a PS1 disc's .iso
    /// falls through to Fig).
    private func importKumquatZip(_ src: URL, into result: inout ImportResult) throws -> Bool {
        let zip = try ZipReader(data: Data(contentsOf: src, options: .mappedIfSafe))
        let entries = zip.entries.filter { !$0.isDirectory && !$0.name.hasPrefix("__MACOSX/") && !$0.fileName.hasPrefix("._") }
        let exts = entries.map { ($0.fileName as NSString).pathExtension.lowercased() }
        guard !exts.contains("cue"), !exts.contains("bin") else { return false }
        let psp = entries.filter { Fruit.kumquat.romExtensions.contains(($0.fileName as NSString).pathExtension.lowercased()) }
        guard psp.count == 1, let entry = psp.first else { return false }
        // Probe it where it'll live; a refused file is removed again.
        let staged = uniqueDestination(for: ".\(entry.fileName).import", in: gamesFolder(.kumquat))
        try zip.extract(entry).write(to: staged, options: .atomic)
        guard let probe = KumquatCore.probe(staged) else {
            try? fm.removeItem(at: staged)
            if (entry.fileName as NSString).pathExtension.lowercased() == "iso" { return false }
            result.skipped.append("\(src.lastPathComponent): not a PSP game")
            return true
        }
        let named = URL(fileURLWithPath: entry.fileName)
        let name = KumquatLibrary.ebootName(for: named, probe: probe) ?? entry.fileName
        let dest = uniqueDestination(for: name, in: gamesFolder(.kumquat))
        do {
            try fm.moveItem(at: staged, to: dest)
        } catch {
            try? fm.removeItem(at: staged)
            throw error
        }
        result.imported.append(probe.encrypted ? "\(dest.lastPathComponent) (encrypted, can't be played)" : dest.lastPathComponent)
        return true
    }

    /// A zip holding disc images (.cue/.iso/.bin): unpacked whole into a folder named after the
    /// zip, kept if it's a playable disc set. Returns false for a zip without disc images (the
    /// caller then imports it as a ROM zip).
    private func importDiscZip(_ src: URL, into result: inout ImportResult) throws -> Bool {
        let zip = try ZipReader(data: Data(contentsOf: src, options: .mappedIfSafe))
        let entries = zip.entries.filter { !$0.isDirectory && !$0.name.hasPrefix("__MACOSX/") && !$0.fileName.hasPrefix("._") }
        guard entries.contains(where: { DiscSet.discExtensions.contains(($0.fileName as NSString).pathExtension.lowercased()) }) else {
            return false
        }
        let folder = newFigFolder(src.deletingPathExtension().lastPathComponent)
        do {
            for entry in entries {
                // Entry paths stay relative to the folder ("Disc 1/x.cue"); never outside it.
                let parts = entry.name.split(separator: "/").filter { $0 != ".." && $0 != "." }
                guard !parts.isEmpty else { continue }
                let dest = parts.reduce(folder) { $0.appending(path: String($1)) }
                try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try zip.extract(entry).write(to: dest, options: .atomic)
            }
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
        // A zip with one top-level folder holding the game ("Quest/Quest.cue"): lift its
        // contents up, unless that folder is itself a "Disc N".
        let top = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        if top.count == 1, (try? top[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
           DiscSet.discNumber(top[0].lastPathComponent) == nil {
            let inner = top[0]
            for item in (try? fm.contentsOfDirectory(at: inner, includingPropertiesForKeys: nil)) ?? [] {
                try? fm.moveItem(at: item, to: folder.appending(path: item.lastPathComponent))
            }
            try? fm.removeItem(at: inner)
        }
        if case .failure(let error) = DiscSet.load(folder: folder) {
            try? fm.removeItem(at: folder)
            result.skipped.append("\(src.lastPathComponent): \(error)")
            return true
        }
        result.imported.append(folder.lastPathComponent)
        return true
    }

    // MARK: Battery saves

    func loadSave(for game: Game) -> Data? {
        try? Data(contentsOf: game.saveURL)
    }

    /// Cherry (UI-SPEC §17): one generation of the `.sav` as `<Title>.sav.bak`, taken before the
    /// first battery write after a state load rolled the save back. Nothing to keep: no-op.
    func backUpSave(for game: Game) {
        let backup = game.saveBackupURL
        guard fm.fileExists(atPath: game.saveURL.path(percentEncoded: false)) else { return }
        try? fm.removeItem(at: backup)
        try? fm.copyItem(at: game.saveURL, to: backup)
    }

    /// Atomic write (temp + rename), so a crash mid-write never leaves half a save.
    func writeSave(_ data: Data, for game: Game) throws {
        try data.write(to: game.saveURL, options: .atomic)
    }
}
