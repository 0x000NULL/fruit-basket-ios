import XCTest
@testable import FruitBasket

/// UI-SPEC 6: Continue from auto.state; fall back silently to a cold boot from the .sav.
final class ResumeTests: XCTestCase {
    private var documents: URL!
    private var store: GameStore!
    private var game: Game!
    private var rom: Data!
    private var states: StateStore!

    override func setUpWithError() throws {
        documents = FileManager.default.temporaryDirectory.appending(path: "ResumeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        store = GameStore(documents: documents)
        let src = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "AccuracyCoin", withExtension: "nes"))
        rom = try Data(contentsOf: src)
        let dest = store.gamesFolder(.crabapple).appending(path: "AccuracyCoin.nes")
        try rom.write(to: dest)
        game = Game(fruit: .crabapple, url: dest)
        states = StateStore(documents: documents, fruit: .crabapple, romSHA1: StateStore.sha1Hex(rom))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: documents)
    }

    func testColdBootWithoutAutoState() throws {
        let (_, resumed) = try GameSession.boot(game: game, rom: rom, store: store, states: states)
        XCTAssertFalse(resumed)
    }

    func testContinuesFromAutoState() throws {
        // Play 90 frames, keep that state as auto.state, and note the next frame's picture.
        let first = try NESCore(rom: rom)
        for _ in 0..<90 { try first.runFrame() }
        try states.writeAuto(first.saveState())
        try first.runFrame()
        let expected = first.framebufferData()

        let (core, resumed) = try GameSession.boot(game: game, rom: rom, store: store, states: states)
        XCTAssertTrue(resumed)
        try core.runFrame()
        XCTAssertEqual(core.framebufferData(), expected)
    }

    func testBrokenAutoStateFallsBackAndIsDiscarded() throws {
        try states.writeAuto(Data(repeating: 0x5A, count: 512)) // valid file, not a core state
        let (core, resumed) = try GameSession.boot(game: game, rom: rom, store: store, states: states)
        XCTAssertFalse(resumed)
        XCTAssertNil(states.readAuto(), "the stale auto.state is removed")
        XCTAssertNoThrow(try core.runFrame())
    }
}
