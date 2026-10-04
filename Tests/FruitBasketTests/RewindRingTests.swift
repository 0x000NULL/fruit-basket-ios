import XCTest
@testable import FruitBasket

final class RewindRingTests: XCTestCase {
    private func blob(_ tag: UInt8, _ size: Int = 10) -> Data { Data(repeating: tag, count: size) }

    func testPopsNewestFirst() {
        let ring = RewindRing(budgetBytes: 1000)
        for i in 1...5 { ring.push(blob(UInt8(i))) }
        XCTAssertEqual(ring.count, 5)
        XCTAssertEqual(ring.pop(), blob(5))
        XCTAssertEqual(ring.pop(), blob(4))
        XCTAssertEqual(ring.bytes, 30)
    }

    func testBudgetDropsOldest() {
        let ring = RewindRing(budgetBytes: 35)
        for i in 1...5 { ring.push(blob(UInt8(i))) }
        XCTAssertEqual(ring.count, 3, "only 3 x 10 bytes fit in 35")
        XCTAssertLessThanOrEqual(ring.bytes, 35)
        XCTAssertEqual(ring.pop(), blob(5))
        XCTAssertEqual(ring.pop(), blob(4))
        XCTAssertEqual(ring.pop(), blob(3))
        XCTAssertNil(ring.pop())
        XCTAssertEqual(ring.bytes, 0)
    }

    func testOversizedSnapshotIsIgnored() {
        let ring = RewindRing(budgetBytes: 5)
        ring.push(blob(1, 10))
        XCTAssertTrue(ring.isEmpty)
    }

    func testOrderSurvivesCompaction() {
        let ring = RewindRing(budgetBytes: 100 * 4)
        for i in 0..<2000 { ring.push(Data(withUnsafeBytes(of: UInt32(i).littleEndian, Array.init))) }
        XCTAssertEqual(ring.count, 100)
        for i in stride(from: 1999, through: 1900, by: -1) {
            XCTAssertEqual(ring.pop(), Data(withUnsafeBytes(of: UInt32(i).littleEndian, Array.init)))
        }
        XCTAssertTrue(ring.isEmpty)
    }

    /// The real NES states fit the budget comfortably: 10 s at one snapshot every 2 frames.
    func testTenSecondsOfNESStatesFitTheBudget() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "AccuracyCoin", withExtension: "nes"))
        let core = try NESCore(rom: Data(contentsOf: url))
        let ring = RewindRing(budgetBytes: GameSession.rewindBudgetBytes)
        for frame in 1...600 {
            try core.runFrame()
            if frame % 2 == 0 { ring.push(try core.saveState()) }
        }
        XCTAssertEqual(ring.count, 300, "nothing dropped within 10 s")
        XCTAssertLessThan(ring.bytes, GameSession.rewindBudgetBytes / 2, "\(ring.bytes) bytes for 10 s")
    }

    /// Stepping back lands on the earlier picture: snapshot at frame 60, run on, load it, run
    /// one frame, and the picture equals frame 61's.
    func testSnapshotRestoresTheEarlierPicture() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "AccuracyCoin", withExtension: "nes"))
        let core = try NESCore(rom: Data(contentsOf: url))
        for _ in 0..<60 { try core.runFrame() }
        let snapshot = try core.saveState()
        try core.runFrame()
        let frame61 = core.framebufferData()
        for _ in 0..<60 { try core.runFrame() }
        try core.loadState(snapshot)
        try core.runFrame()
        XCTAssertEqual(core.framebufferData(), frame61)
    }
}
