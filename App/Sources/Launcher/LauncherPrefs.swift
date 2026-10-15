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
    /// Per-game Kiwi Avenue Pad 6 (Game sheet › Settings… › 6-button pad). Absent: off.
    static func sixButtonKey(_ game: Game) -> String { "sixButton.\(game.relativePath)" }
}

/// Settings › Play › Frame queue (UI-SPEC §7): 2 or Off, for the fruits that opt in.
enum FrameQueuePrefs {
    static let key = "frameQueueOn"
    /// The lead when the queue is on.
    static let onDepth = 2

    /// The lead a new session runs `fruit` with: 2 for a fruit on the queue unless the setting is
    /// Off, else 0 (the lockstep loop). Read at game start, so a change applies from the next one.
    static func depth(for fruit: Fruit, defaults: UserDefaults = .standard) -> Int {
        guard fruit.usesFrameQueue else { return 0 }
        let on = (defaults.object(forKey: key) as? Bool) ?? true
        return on ? onDepth : 0
    }
}

extension Fruit {
    /// Runs on the frame queue (UI-SPEC §7): a fruit whose frames vary a lot in cost.
    var usesFrameQueue: Bool {
        switch self {
        case .kumquat: true
        default: false
        }
    }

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
        GrowingFruit(name: "Starfruit", console: "N64"),
        GrowingFruit(name: "Mangosteen", console: "GameCube"),
    ]
}
