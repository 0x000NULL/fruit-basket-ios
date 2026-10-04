import XCTest
@testable import FruitBasket

/// Builds small .zip files for the tests (stored or deflated entries).
enum TestZip {
    struct Item {
        var name: String
        var data: Data
        var deflate = false
    }

    static func make(_ items: [Item]) throws -> Data {
        var out = Data()
        var central = Data()
        for item in items {
            var packed = item.data
            if item.deflate {
                packed = try (item.data as NSData).compressed(using: .zlib) as Data
            }
            let crc = CRC32.checksum(item.data)
            let name = Data(item.name.utf8)
            let offset = UInt32(out.count)
            let method: UInt16 = item.deflate ? 8 : 0

            out.le32(0x0403_4B50); out.le16(20); out.le16(0x0800); out.le16(method)
            out.le16(0); out.le16(0); out.le32(crc)
            out.le32(UInt32(packed.count)); out.le32(UInt32(item.data.count))
            out.le16(UInt16(name.count)); out.le16(0)
            out.append(name); out.append(packed)

            central.le32(0x0201_4B50); central.le16(20); central.le16(20); central.le16(0x0800); central.le16(method)
            central.le16(0); central.le16(0); central.le32(crc)
            central.le32(UInt32(packed.count)); central.le32(UInt32(item.data.count))
            central.le16(UInt16(name.count)); central.le16(0); central.le16(0)
            central.le16(0); central.le16(0); central.le32(0); central.le32(offset)
            central.append(name)
        }
        let cdOffset = UInt32(out.count)
        out.append(central)
        out.le32(0x0605_4B50); out.le16(0); out.le16(0)
        out.le16(UInt16(items.count)); out.le16(UInt16(items.count))
        out.le32(UInt32(central.count)); out.le32(cdOffset); out.le16(0)
        return out
    }
}

private extension Data {
    mutating func le16(_ v: UInt16) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func le32(_ v: UInt32) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
}

final class ZipReaderTests: XCTestCase {
    func testCRC32KnownValue() {
        XCTAssertEqual(CRC32.checksum(Data("123456789".utf8)), 0xCBF4_3926)
    }

    func testStoredAndDeflatedEntries() throws {
        let rom: [UInt8] = (0..<4096).map { i in UInt8(i % 251) }
        let zip = try TestZip.make([
            .init(name: "readme.txt", data: Data("hi".utf8)),
            .init(name: "Game (USA).gba", data: Data(rom), deflate: true),
        ])
        let reader = try ZipReader(data: zip)
        XCTAssertEqual(reader.entries.map(\.name), ["readme.txt", "Game (USA).gba"])
        XCTAssertEqual(try reader.extract(reader.entries[0]), Data("hi".utf8))
        XCTAssertEqual(try reader.extract(reader.entries[1]), Data(rom))
    }

    func testNotAZip() {
        XCTAssertThrowsError(try ZipReader(data: Data("definitely not a zip file at all".utf8))) {
            XCTAssertEqual($0 as? ZipReader.ZipError, .notAZip)
        }
    }

    func testCorruptDataFailsTheCRC() throws {
        var zip = try TestZip.make([.init(name: "a.nes", data: Data(repeating: 7, count: 64))])
        // Flip a byte inside the stored data (after the 30-byte header and the 5-byte name).
        zip[30 + 5 + 10] ^= 0xFF
        let reader = try ZipReader(data: zip)
        XCTAssertThrowsError(try reader.extract(reader.entries[0])) {
            XCTAssertEqual($0 as? ZipReader.ZipError, .corrupt("CRC"))
        }
    }
}

final class ImportTests: XCTestCase {
    private var root: URL!
    private var store: GameStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "ImportTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "in"), withIntermediateDirectories: true)
        store = GameStore(documents: root.appending(path: "Documents"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func file(_ name: String, _ data: Data = Data(repeating: 1, count: 32)) throws -> URL {
        let url = root.appending(path: "in").appending(path: name)
        try data.write(to: url)
        return url
    }

    func testRoutesByExtension() throws {
        let result = store.importFiles([try file("a.gba"), try file("b.NES"), try file("notes.txt")])
        XCTAssertEqual(Set(result.imported), ["a.gba", "b.NES"])
        XCTAssertEqual(result.skipped, ["notes.txt"])
        XCTAssertEqual(store.games.first { $0.title == "a" }?.fruit, .strawberry)
        XCTAssertEqual(store.games.first { $0.title == "b" }?.fruit, .crabapple)
    }

    func testDuplicateNamesGetANumber() throws {
        let src = try file("game.nes")
        store.importFiles([src])
        let second = store.importFiles([src])
        XCTAssertEqual(second.imported, ["game 2.nes"])
        XCTAssertEqual(store.games.count, 2)
    }

    func testZipImportsItsFirstGameEntry() throws {
        let rom = Data(repeating: 0x42, count: 2048)
        let zip = try TestZip.make([
            .init(name: "__MACOSX/._Hello.gba", data: Data(repeating: 0, count: 16)),
            .init(name: "docs/readme.txt", data: Data("x".utf8)),
            .init(name: "roms/Hello.gba", data: rom, deflate: true),
            .init(name: "roms/Other.nes", data: rom),
        ])
        let result = store.importFiles([try file("pack.zip", zip)])
        XCTAssertEqual(result.imported, ["Hello.gba"])
        let game = try XCTUnwrap(store.games.first)
        XCTAssertEqual(game.fruit, .strawberry)
        XCTAssertEqual(try Data(contentsOf: game.url), rom)
        XCTAssertEqual(game.relativePath, "Strawberry/games/Hello.gba")
    }

    func testZipWithoutAGameIsSkipped() throws {
        let zip = try TestZip.make([.init(name: "readme.txt", data: Data("x".utf8))])
        let result = store.importFiles([try file("empty.zip", zip)])
        XCTAssertEqual(result.skipped, ["empty.zip"])
        XCTAssertTrue(store.games.isEmpty)
    }

    func testRemoveWithSaves() throws {
        store.importFiles([try file("a.gba")])
        let game = try XCTUnwrap(store.games.first)
        try Data([1]).write(to: game.saveURL)
        store.remove(game, alsoSaves: true)
        XCTAssertTrue(store.games.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.saveURL.path()))
    }
}
