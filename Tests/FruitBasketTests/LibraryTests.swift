import XCTest
@testable import FruitBasket

final class LibraryQueryTests: XCTestCase {
    private func game(_ fruit: Fruit, _ title: String) -> Game {
        let ext = fruit == .strawberry ? "gba" : "nes"
        return Game(fruit: fruit, url: URL(fileURLWithPath: "/tmp/\(fruit.name)/games/\(title).\(ext)"))
    }

    private lazy var zelda = game(.crabapple, "Zelda")
    private lazy var advance = game(.strawberry, "Advance Wars")
    private lazy var metroid = game(.strawberry, "Metroid Fusion")
    private lazy var kirby = game(.crabapple, "Kirby")
    private lazy var all = [zelda, advance, metroid, kirby]

    private let day: TimeInterval = 86_400
    private lazy var records: [String: LibraryRecord] = [
        zelda.relativePath: LibraryRecord(lastPlayed: Date(timeIntervalSince1970: 3 * day), playSeconds: 100, playCount: 1),
        metroid.relativePath: LibraryRecord(lastPlayed: Date(timeIntervalSince1970: 5 * day), playSeconds: 50, playCount: 2),
        kirby.relativePath: LibraryRecord(lastPlayed: nil, playSeconds: 400, playCount: 0),
    ]

    private func record(_ g: Game) -> LibraryRecord { records[g.relativePath] ?? LibraryRecord() }

    func testSortTitle() {
        let q = LibraryQuery(sort: .title)
        XCTAssertEqual(q.apply(all, record: record).map(\.title), ["Advance Wars", "Kirby", "Metroid Fusion", "Zelda"])
    }

    func testSortRecentPutsNeverPlayedLastByTitle() {
        let q = LibraryQuery(sort: .recent)
        XCTAssertEqual(q.apply(all, record: record).map(\.title), ["Metroid Fusion", "Zelda", "Advance Wars", "Kirby"])
    }

    func testSortMostPlayed() {
        let q = LibraryQuery(sort: .mostPlayed)
        XCTAssertEqual(q.apply(all, record: record).map(\.title), ["Kirby", "Zelda", "Metroid Fusion", "Advance Wars"])
    }

    func testFilterChipAndHiddenFruit() {
        var q = LibraryQuery(filter: .strawberry, sort: .title)
        XCTAssertEqual(q.apply(all, record: record).map(\.title), ["Advance Wars", "Metroid Fusion"])
        q = LibraryQuery(sort: .title, hidden: [.crabapple])
        XCTAssertEqual(q.apply(all, record: record).map(\.title), ["Advance Wars", "Metroid Fusion"])
        let counts = LibraryQuery(hidden: [.crabapple]).counts(all)
        XCTAssertEqual(counts.all, 2)
        XCTAssertEqual(counts.byFruit[.crabapple], 0)
        XCTAssertEqual(LibraryQuery().counts(all).byFruit[.strawberry], 2)
    }

    func testFindMatchesTitleConsoleAndExtension() {
        func titles(_ s: String) -> [String] { LibraryQuery(search: s, sort: .title).apply(all, record: record).map(\.title) }
        XCTAssertEqual(titles("metroid"), ["Metroid Fusion"])
        XCTAssertEqual(titles("NES"), ["Kirby", "Zelda"])
        XCTAssertEqual(titles(".gba"), ["Advance Wars", "Metroid Fusion"])
        XCTAssertEqual(titles("strawberry"), ["Advance Wars", "Metroid Fusion"])
        XCTAssertEqual(titles(""), ["Advance Wars", "Kirby", "Metroid Fusion", "Zelda"])
    }

    func testContinueIsTheMostRecentVisibleGame() {
        XCTAssertEqual(LibraryQuery().continueGame(all, record: record)?.title, "Metroid Fusion")
        XCTAssertEqual(LibraryQuery(hidden: [.strawberry]).continueGame(all, record: record)?.title, "Zelda")
        XCTAssertNil(LibraryQuery().continueGame([advance], record: record))
    }
}

final class PlayTimeTests: XCTestCase {
    func testClockAccumulatesAcrossPauses() {
        let t0 = Date(timeIntervalSince1970: 1000)
        var clock = PlayClock()
        clock.resume(at: t0)
        XCTAssertEqual(clock.elapsed(at: t0.addingTimeInterval(30)), 30)
        clock.pause(at: t0.addingTimeInterval(60))
        XCTAssertEqual(clock.elapsed(at: t0.addingTimeInterval(600)), 60, "paused time doesn't count")
        clock.resume(at: t0.addingTimeInterval(600))
        clock.resume(at: t0.addingTimeInterval(605)) // a second resume is ignored
        clock.pause(at: t0.addingTimeInterval(620))
        XCTAssertEqual(clock.accumulated, 80)
        XCTAssertFalse(clock.isRunning)
    }

    func testIndexRecordsAndPersists() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "IndexTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let game = Game(fruit: .crabapple, url: URL(fileURLWithPath: "/x/Crabapple/games/Kirby.nes"))
        let when = Date(timeIntervalSince1970: 1_700_000_000)

        let index = LibraryIndex(folder: folder)
        index.markStarted(game, sha1: "abc", at: when)
        index.addPlayTime(90, to: game, at: when)
        index.addPlayTime(30, to: game, at: when)
        index.addPlayTime(-5, to: game, at: when) // ignored

        let reloaded = LibraryIndex(folder: folder)
        let record = reloaded.record(for: game)
        XCTAssertEqual(record.playSeconds, 120)
        XCTAssertEqual(record.playCount, 1)
        XCTAssertEqual(record.sha1, "abc")
        XCTAssertEqual(record.lastPlayed, when)
        XCTAssertEqual(RelativeDay.playTime(record.playSeconds), "0:02")
    }

    func testCountedStrings() {
        XCTAssertEqual(counted(1, "cartridge"), "1 cartridge")
        XCTAssertEqual(counted(0, "game"), "0 games")
        XCTAssertEqual(counted(2, "game"), "2 games")
    }

    func testRelativeDay() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(RelativeDay.string(now, now: now), "today")
        XCTAssertEqual(RelativeDay.string(now.addingTimeInterval(-86_400), now: now), "yesterday")
        XCTAssertEqual(RelativeDay.string(nil, now: now), "never")
    }
}
