import Foundation

/// UserDefaults keys for launcher choices (Sort and view, Basket › Show in Library,
/// per-game settings). AppStorage reads these by name.
enum LauncherPrefs {
    static let sort = "librarySort"
    static let layout = "libraryLayout"
    static let filter = "libraryFilter"
    /// Comma-separated Fruit raw values hidden from the Library (Basket toggle).
    static let hiddenFruits = "hiddenFruits"

    static func parseHidden(_ raw: String) -> Set<Fruit> {
        Set(raw.split(separator: ",").compactMap { Fruit(rawValue: String($0)) })
    }

    static func serializeHidden(_ fruits: Set<Fruit>) -> String {
        fruits.map(\.rawValue).sorted().joined(separator: ",")
    }

    /// Per-game Integer/Fill override (Game sheet › Settings…). Absent: the Settings default.
    static func scaleModeKey(_ game: Game) -> String { "scaleMode.\(game.relativePath)" }
    /// Per-game NES cheat codes, one per line (Game sheet › Settings…).
    static func cheatsKey(_ game: Game) -> String { "cheats.\(game.relativePath)" }
}

extension Fruit {
    /// 16 px pixel mark (asset catalog, with a night variant).
    var spriteAsset: String { "sprite-\(rawValue)" }
    /// 256 px icon for the Basket card.
    var iconAsset: String { "icon-\(rawValue)" }
}

/// Fruits not in the app yet, shown as "Still growing" in the Basket (UI-SPEC 3.5).
/// No Pomegranate.
struct GrowingFruit: Identifiable, Hashable {
    let name: String
    let console: String
    var id: String { name }
    var iconAsset: String { "icon-\(name.lowercased())" }

    static let all = [
        GrowingFruit(name: "Fig", console: "PS1"),
        GrowingFruit(name: "Starfruit", console: "N64"),
        GrowingFruit(name: "Mangosteen", console: "GameCube"),
        GrowingFruit(name: "Mulberry", console: "SNES"),
        GrowingFruit(name: "Olive", console: "GB · GBC"),
        GrowingFruit(name: "Pear", console: "DS · DSi"),
    ]
}
