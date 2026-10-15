import Foundation

// Starfruit (Nintendo 64) on disk (UI-SPEC §21):
//
//     Starfruit/games/<Title>.z64|.v64|.n64   cartridges, any byte order
//     Starfruit/games/<game_id>.sav           the cartridge's save chip (the desktop's .eep/.sra/.fla)
//     Starfruit/games/<game_id>.mpk           the Controller Pak, 32 KiB
//
// States, covers and play time key on the game_id too, so a .z64 and a .v64 of one game share
// them.

/// Starfruit's per-file facts (the game_id, computed from the header and remembered) and its
/// per-game pak choice.
enum StarfruitLibrary {
    // MARK: The game_id (CORE-ABI v1.5 rule (c))

    /// The image's byte order, from its first word.
    enum ByteOrder: Equatable {
        /// `.z64`: 80 37 12 40.
        case big
        /// `.v64`: each 16-bit pair swapped, 37 80 40 12.
        case byteSwapped
        /// `.n64`: each 32-bit word reversed, 40 12 37 80.
        case little
    }

    static func byteOrder(of firstWord: [UInt8]) -> ByteOrder? {
        guard firstWord.count >= 4 else { return nil }
        switch (firstWord[0], firstWord[1], firstWord[2], firstWord[3]) {
        case (0x80, 0x37, 0x12, 0x40): return .big
        case (0x37, 0x80, 0x40, 0x12): return .byteSwapped
        case (0x40, 0x12, 0x37, 0x80): return .little
        default: return nil
        }
    }

    /// `bytes` (a whole number of words from the start of the image) in big-endian order.
    static func bigEndian(_ bytes: [UInt8], from order: ByteOrder) -> [UInt8] {
        switch order {
        case .big:
            return bytes
        case .byteSwapped:
            var out = bytes
            var i = 0
            while i + 1 < out.count {
                out.swapAt(i, i + 1)
                i += 2
            }
            return out
        case .little:
            var out = bytes
            var i = 0
            while i + 3 < out.count {
                out.swapAt(i, i + 3)
                out.swapAt(i + 1, i + 2)
                i += 4
            }
            return out
        }
    }

    /// CORE-ABI v1.5 rule (c), from the big-endian header: `<game code>-<CRC1>` when the four
    /// game-code bytes (3Bh-3Eh) are ASCII letters or digits; else `n64-<CRC1><CRC2>`; else, both
    /// CRCs zero, `n64-<FNV-1a 64 of the whole big-endian image>` (`wholeImage` is asked for
    /// only then). nil for a file too short to have a header.
    static func gameID(header: [UInt8], wholeImage: () -> [UInt8]?) -> String? {
        guard header.count >= 0x40 else { return nil }
        func word(_ at: Int) -> UInt32 {
            header[at..<at + 4].reduce(0) { $0 << 8 | UInt32($1) }
        }
        func hex8(_ v: UInt32) -> String {
            let s = String(v, radix: 16)
            return String(repeating: "0", count: 8 - s.count) + s
        }
        let crc1 = word(0x10)
        let crc2 = word(0x14)
        let code = header[0x3B...0x3E]
        let alnum = code.allSatisfy { (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) }
        if alnum {
            let text = String(decoding: code, as: UTF8.self).lowercased()
            return "\(text)-\(hex8(crc1))"
        }
        if crc1 != 0 || crc2 != 0 {
            return "n64-\(hex8(crc1))\(hex8(crc2))"
        }
        guard let image = wholeImage() else { return nil }
        let hash = image.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
        let s = String(hash, radix: 16)
        return "n64-" + String(repeating: "0", count: 16 - s.count) + s
    }

    /// The game_id of a cartridge file, any byte order. Reads only the header unless the CRCs
    /// are both zero (homebrew), when the whole image is hashed. nil for a file Starfruit can't
    /// read (no N64 byte-order word).
    static func gameID(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let raw = try? handle.read(upToCount: 0x40), raw.count == 0x40,
              let order = byteOrder(of: Array(raw.prefix(4))) else { return nil }
        let header = bigEndian(Array(raw), from: order)
        return gameID(header: header) {
            guard let all = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
            // A stray odd byte at the end (a trimmed dump) stays where it is.
            return bigEndian(Array(all), from: order)
        }
    }

    // MARK: Remembered per file

    private struct Cached: Codable {
        var size: Int
        var modified: Date
        var gameID: String
    }

    private static func cacheKey(_ game: Game) -> String { "starfruitGameID.\(game.relativePath)" }

    /// The game's id, computed once per file and remembered by path, size and modification date
    /// (a create would read the whole cartridge, up to 64 MB; UI-SPEC §21). nil when the file
    /// isn't an N64 image.
    static func gameID(for game: Game, defaults: UserDefaults = .standard) -> String? {
        guard let values = try? game.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize, let modified = values.contentModificationDate else { return nil }
        if let data = defaults.data(forKey: cacheKey(game)),
           let cached = try? JSONDecoder().decode(Cached.self, from: data),
           cached.size == size, cached.modified == modified {
            return cached.gameID
        }
        guard let id = gameID(of: game.url) else { return nil }
        if let data = try? JSONEncoder().encode(Cached(size: size, modified: modified, gameID: id)) {
            defaults.set(data, forKey: cacheKey(game))
        }
        return id
    }

    /// Forgets a removed game's id and pak choice.
    static func forget(_ game: Game, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: cacheKey(game))
        defaults.removeObject(forKey: pakKey(game))
    }

    /// What saves, states, covers and play time key on: the game_id, or the title for a file
    /// that isn't an N64 image (it won't boot anyway).
    static func key(for game: Game) -> String {
        gameID(for: game) ?? game.title
    }

    /// `Starfruit/games/<game_id>.mpk`, beside the `.sav`.
    static func pakURL(for game: Game) -> URL {
        game.url.deletingLastPathComponent().appending(path: "\(key(for: game)).mpk")
    }

    // MARK: The pak (Game sheet › Settings… › Controller pak)

    static func pakKey(_ game: Game) -> String { "starfruitPak.\(game.relativePath)" }

    static func pak(for game: Game, defaults: UserDefaults = .standard) -> N64Pak {
        guard defaults.object(forKey: pakKey(game)) != nil else { return .controllerPak }
        return N64Pak(rawValue: defaults.integer(forKey: pakKey(game))) ?? .controllerPak
    }

    static func setPak(_ pak: N64Pak, for game: Game, defaults: UserDefaults = .standard) {
        defaults.set(pak.rawValue, forKey: pakKey(game))
    }
}
