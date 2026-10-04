import XCTest
@testable import FruitBasket

final class StateStoreTests: XCTestCase {
    private var documents: URL!

    override func setUpWithError() throws {
        documents = FileManager.default.temporaryDirectory.appending(path: "StateStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: documents)
    }

    private func store() -> StateStore {
        StateStore(documents: documents, fruit: .crabapple, romSHA1: "da39a3ee5e6b4b0d3255bfef95601890afd80709")
    }

    /// UI-SPEC 6: States/<Fruit>/<rom-sha1>/slotN.state + .png, auto.state.
    func testFileNaming() {
        let s = store()
        let base = "States/Crabapple/da39a3ee5e6b4b0d3255bfef95601890afd80709/"
        XCTAssertTrue(s.stateURL(slot: 3).path().hasSuffix(base + "slot3.state"), s.stateURL(slot: 3).path())
        XCTAssertTrue(s.thumbnailURL(slot: 3).path().hasSuffix(base + "slot3.png"))
        XCTAssertTrue(s.autoURL.path().hasSuffix(base + "auto.state"))
    }

    func testSHA1() {
        XCTAssertEqual(StateStore.sha1Hex(Data()), "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        XCTAssertEqual(StateStore.sha1Hex(Data("abc".utf8)), "a9993e364706816aba3e25717850c26c9cd0d89d")
    }

    func testCompressionRoundTripAndRejectsForeignFiles() throws {
        let raw = Data((0..<100_000).map { UInt8($0 % 7) })
        let packed = try StateStore.compress(raw)
        XCTAssertLessThan(packed.count, raw.count / 10)
        XCTAssertEqual(try StateStore.decompress(packed), raw)
        XCTAssertThrowsError(try StateStore.decompress(Data("NESS not ours".utf8)))
    }

    func testWriteUndoAndCommit() throws {
        let s = store()
        XCTAssertNil(s.info(slot: 1))

        XCTAssertNil(try s.write(state: Data([1, 1, 1]), thumbnailPNG: nil, slot: 1), "slot was empty")
        s.commit(slot: 1)
        XCTAssertEqual(try s.read(slot: 1), Data([1, 1, 1]))

        // Overwrite, then Undo: the first state comes back.
        XCTAssertNotNil(try s.write(state: Data([2, 2]), thumbnailPNG: nil, slot: 1))
        XCTAssertEqual(try s.read(slot: 1), Data([2, 2]))
        s.undo(slot: 1)
        XCTAssertEqual(try s.read(slot: 1), Data([1, 1, 1]))

        // Overwrite, then commit: the new state stays and Undo has nothing left to restore.
        try s.write(state: Data([3]), thumbnailPNG: nil, slot: 1)
        s.commit(slot: 1)
        XCTAssertEqual(try s.read(slot: 1), Data([3]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: s.stateURL(slot: 1).appendingPathExtension("prev").path()))

        // Undo of a save into an empty slot empties it again.
        try s.write(state: Data([4]), thumbnailPNG: nil, slot: 2)
        s.undo(slot: 2)
        XCTAssertNil(s.info(slot: 2))
    }

    func testAutoState() throws {
        let s = store()
        XCTAssertNil(s.readAuto())
        try s.writeAuto(Data([9, 8, 7]))
        XCTAssertEqual(s.readAuto(), Data([9, 8, 7]))
        s.deleteAuto()
        XCTAssertNil(s.readAuto())
    }

    func testThumbnailFromRGBA() {
        let bytes: [UInt8] = (0..<24).map { i in i % 4 == 3 ? 255 : UInt8(i * 10) }
        let rgba = Data(bytes)
        let image = Thumbnail.image(rgba: rgba, width: 3, height: 2)
        XCTAssertEqual(image?.size, CGSize(width: 3, height: 2))
        XCTAssertNotNil(Thumbnail.png(rgba: rgba, width: 3, height: 2))
        XCTAssertNil(Thumbnail.image(rgba: Data([1, 2]), width: 3, height: 2), "too short")
    }
}
