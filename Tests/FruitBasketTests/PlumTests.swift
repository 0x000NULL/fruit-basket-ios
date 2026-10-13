import FBCore
import XCTest
@testable import FruitBasket

/// Plum (Genesis / Mega Drive, CORE-ABI v1.3 with the v1.0 and v1.1 calls and the 4:3 flag): the
/// fruit, the header's 6-button pad, the overlay rows and a session (UI-SPEC §19).
final class PlumTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "PlumTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func hello() throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "plum-hello", withExtension: "md"), "plum-hello.md not bundled")
        return try Data(contentsOf: url)
    }

    /// hello with "6" in its device support field.
    private func sixButtonHello() throws -> Data {
        var rom = try hello()
        rom[rom.startIndex + 0x191] = UInt8(ascii: "6")
        return rom
    }

    // MARK: The fruit

    func testPlumIsNumberElevenWithMDGenAndSMD() {
        XCTAssertEqual(Fruit.forExtension("md"), .plum)
        XCTAssertEqual(Fruit.forExtension("GEN"), .plum)
        XCTAssertEqual(Fruit.forExtension("smd"), .plum)
        XCTAssertNotEqual(Fruit.forExtension("bin"), .plum, "a lone .bin stays a PS1 disc")
        XCTAssertEqual(Fruit.plum.number, 11)
        XCTAssertEqual(Fruit.plum.system, "Genesis")
        XCTAssertEqual(Fruit.plum.consoles, "Genesis · Mega Drive")
        XCTAssertEqual(Fruit.plum.slotAspect, 4.0 / 3.0, accuracy: 0.0001)
    }

    // MARK: The 6-button pad

    func testTheHeaderPicksTheSixButtonPad() throws {
        XCTAssertFalse(try PlumCore(rom: hello()).sixButton, "hello lists \"J\", a 3-button pad")
        XCTAssertTrue(try PlumCore(rom: sixButtonHello()).sixButton)
        XCTAssertFalse(GenesisHeader.sixButton(Data(count: 0x100)), "too short for a header")
    }

    /// An interleaved `.smd` is read through its de-interleaved first block, as plum reads it.
    func testAnInterleavedImageIsReadDeinterleaved() throws {
        var raw = [UInt8](try sixButtonHello())
        raw += [UInt8](repeating: 0, count: 0x4000 - raw.count)
        var smd = [UInt8](repeating: 0, count: 512)
        smd[8] = 0xAA
        smd[9] = 0xBB
        smd += (0 ..< 0x2000).map { raw[2 * $0 + 1] } + (0 ..< 0x2000).map { raw[2 * $0] }
        XCTAssertTrue(GenesisHeader.looksInterleaved(smd))
        XCTAssertTrue(GenesisHeader.sixButton(Data(smd)))
        XCTAssertFalse(GenesisHeader.sixButton(Data(smd[512...])), "the raw interleaved bytes have no header")
    }

    func testTheOverlayAddsXYZAndModeForASixButtonPad() {
        typealias Safe = (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat)
        let cases: [(CGSize, Safe)] = [
            (CGSize(width: 393, height: 852), (59, 0, 34, 0)),
            (CGSize(width: 852, height: 393), (0, 59, 21, 59)),
        ]
        for (size, safe) in cases {
            let three = OverlayLayout.make(fruit: .plum, size: size, safe: safe)
            XCTAssertEqual(Set(three.items.compactMap { $0.control == .dpad ? nil : $0.label }).intersection(["A", "B", "C", "X", "Y", "Z", "Mode"]),
                           ["A", "B", "C"])
            XCTAssertEqual(three.items.first { $0.control == .button(.a) }?.label, "C", "C is east, bit A")
            XCTAssertEqual(three.items.first { $0.control == .button(.y) }?.label, "A", "A is west, bit Y")
            XCTAssertNil(three.items.first { $0.control == .button(.select) })

            let six = OverlayLayout.make(fruit: .plum, size: size, safe: safe, sixButton: true)
            let labels = Dictionary(uniqueKeysWithValues: six.items.compactMap { item -> (String, CGRect)? in
                item.control == .dpad ? nil : (item.label, item.frame)
            })
            for key in ["A", "B", "C", "X", "Y", "Z", "Mode", "Start"] {
                XCTAssertNotNil(labels[key], key)
            }
            XCTAssertEqual(six.items.first { $0.control == .button(.select) }?.label, "Mode")
            XCTAssertEqual(six.items.first { $0.control == .button(.l) }?.label, "X")
            XCTAssertEqual(six.items.first { $0.control == .button(.r) }?.label, "Z")
            XCTAssertLessThan(labels["X"]!.maxY, labels["A"]!.minY, "X Y Z sit above A B C")
            XCTAssertEqual(labels["Y"]!.midX, labels["B"]!.midX, accuracy: 0.5)
        }
    }

    // MARK: Session

    /// The Game sheet's Play on the seeded test ROM: 4:3 (no Aspect row), a 3-button pad, no
    /// battery save.
    func testPlayStartsASessionWithAThreeButtonPad() throws {
        let store = GameStore(documents: root.appending(path: "docs", directoryHint: .isDirectory))
        try hello().write(to: store.gamesFolder(.plum).appending(path: "plum-hello.md"))
        store.rescan()
        let game = try XCTUnwrap(store.games.first { $0.fruit == .plum })
        defer {
            for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(game.relativePath) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let launcher = GameLauncher(store: store, index: LibraryIndex(folder: root.appending(path: "index", directoryHint: .isDirectory)))
        launcher.play(game)
        XCTAssertNil(launcher.failure, launcher.failure ?? "")
        let session = try XCTUnwrap(launcher.playing)
        XCTAssertFalse(session.sixButton)
        XCTAssertFalse(session.aspectApplies, "every Genesis frame fills 4:3")
        XCTAssertFalse(session.hasBatterySave)
        launcher.quit()
        XCTAssertFalse(FileManager.default.fileExists(atPath: game.saveURL.path(percentEncoded: false)))
    }
}
