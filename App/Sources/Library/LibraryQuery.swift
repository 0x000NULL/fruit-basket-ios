import Foundation

/// Sort and view (UI-SPEC 3.3).
enum LibrarySort: String, CaseIterable, Identifiable, Sendable {
    case recent
    case title
    case mostPlayed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: "Recent"
        case .title: "A–Z"
        case .mostPlayed: "Most played"
        }
    }
}

enum LibraryLayout: String, CaseIterable, Identifiable, Sendable {
    case covers
    case list

    var id: String { rawValue }
    var label: String { self == .covers ? "Covers" : "List" }
}

/// What the Library shows: filter chip, search text, sort, and fruits hidden from the Library in
/// the Basket. Pure, so sorting and filtering are tested directly.
struct LibraryQuery: Equatable, Sendable {
    var filter: Fruit?
    var search = ""
    var sort: LibrarySort = .recent
    var hidden: Set<Fruit> = []

    func apply(_ games: [Game], record: (Game) -> LibraryRecord) -> [Game] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        let visible = games.filter { game in
            !hidden.contains(game.fruit)
                && (filter == nil || game.fruit == filter)
                && (needle.isEmpty || Self.matches(game, needle))
        }
        let byTitle: (Game, Game) -> Bool = { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        switch sort {
        case .title:
            return visible.sorted(by: byTitle)
        case .recent:
            return visible.sorted { a, b in
                let ra = record(a).lastPlayed, rb = record(b).lastPlayed
                switch (ra, rb) {
                case let (x?, y?) where x != y: return x > y
                case (.some, nil): return true
                case (nil, .some): return false
                default: return byTitle(a, b)
                }
            }
        case .mostPlayed:
            return visible.sorted { a, b in
                let sa = record(a).playSeconds, sb = record(b).playSeconds
                return sa != sb ? sa > sb : byTitle(a, b)
            }
        }
    }

    /// Chip counts: games per fruit, ignoring the chip and search (hidden fruits excluded).
    func counts(_ games: [Game]) -> (all: Int, byFruit: [Fruit: Int]) {
        let visible = games.filter { !hidden.contains($0.fruit) }
        var byFruit: [Fruit: Int] = [:]
        for fruit in Fruit.allCases { byFruit[fruit] = visible.filter { $0.fruit == fruit }.count }
        return (visible.count, byFruit)
    }

    /// The Continue card: the most recently played visible game.
    func continueGame(_ games: [Game], record: (Game) -> LibraryRecord) -> Game? {
        games
            .filter { !hidden.contains($0.fruit) }
            .compactMap { game in record(game).lastPlayed.map { (game, $0) } }
            .max { $0.1 < $1.1 }?
            .0
    }

    /// Find matches the title, the fruit or console name, or the file extension (UI-SPEC 3.1).
    static func matches(_ game: Game, _ needle: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let n = needle.hasPrefix(".") ? String(needle.dropFirst()) : needle
        return game.title.range(of: n, options: options) != nil
            || game.fruit.name.range(of: n, options: options) != nil
            || game.fruit.system.range(of: n, options: options) != nil
            || game.url.pathExtension.compare(n, options: options) == .orderedSame
    }
}

/// "1 game", "2 games", "1 cartridge"... (English; the app isn't localised yet).
func counted(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
    "\(n) \(n == 1 ? singular : (plural ?? singular + "s"))"
}

/// "today", "yesterday", "Oct 2" for captions and facts.
enum RelativeDay {
    static func string(_ date: Date?, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let date else { return "never" }
        if calendar.isDate(date, inSameDayAs: now) { return "today" }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: y) { return "yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// Play time as H:MM.
    static func playTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}
