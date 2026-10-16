import XCTest
@testable import FruitBasket

/// The bundled notices.json (scripts/gen-licences.py). CI's `gen-licences.py --check` proves it
/// matches what fbcore links; these prove the app ships it and can show every entry.
final class LicencesTests: XCTestCase {
    private func notices() throws -> Notices {
        try XCTUnwrap(Notices.bundled(), "Licences/notices.json is missing from the app bundle or doesn't decode")
    }

    func testSchemaIsTheOneTheAppReads() throws {
        XCTAssertEqual(try notices().schema, Notices.supportedSchema)
    }

    func testEveryEntryHasItsFullText() throws {
        let notices = try notices()
        XCTAssertFalse(notices.entries.isEmpty)
        for entry in notices.entries {
            // A data entry (a set list, a public-domain font) is a credit line, not a licence text.
            if entry.kind == .data {
                XCTAssertNotNil(entry.credit, "\(entry.name) has no credit")
            } else {
                XCTAssertFalse(entry.texts.isEmpty, "\(entry.name) has no licence text")
            }
            for id in entry.texts + entry.notices {
                let text = try XCTUnwrap(notices.texts[id], "\(entry.name): text \(id) is missing")
                XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(entry.name): text \(id) is empty")
            }
        }
    }

    func testEveryFruitIsCoveredByACoreEntry() throws {
        let used = Set(try notices().entries(.core).flatMap(\.usedBy))
        for fruit in Fruit.allCases {
            XCTAssertTrue(used.contains(fruit.name), "\(fruit.name) has no core notice")
        }
    }

    func testFixedEntriesArePresent() throws {
        let notices = try notices()
        XCTAssertFalse(notices.entries(.std).isEmpty, "the Rust standard library is statically linked")
        XCTAssertEqual(Set(notices.entries(.font).map(\.name)), ["Archivo", "Source Serif 4", "IBM Plex Mono", "Silkscreen"])
        XCTAssertTrue(notices.entries(.maven).isEmpty, "Maven entries are Android's")
    }

    func testCratesTheCoresShareAreListed() throws {
        let crates = Dictionary(uniqueKeysWithValues: try notices().entries(.crate).map { ($0.name, $0) })
        // Every core serialises its states with these two; Kumquat's decoders are the reason the
        // screen exists in its current form.
        for name in ["serde", "bincode", "chd", "rusty_h264-decoder", "rusty_h264-common"] {
            XCTAssertNotNil(crates[name], "\(name) is linked but has no notice")
        }
        XCTAssertEqual(crates["bincode"]?.usedBy.count, Fruit.allCases.count)
    }

    /// The facts lines read as Android's do (UI-SPEC, Settings › About › Licences).
    func testFactsWording() throws {
        let notices = try notices()
        func facts(_ kind: Notices.Kind, _ name: String) throws -> [String] {
            notices.facts(try XCTUnwrap(notices.entries(kind).first { $0.name == name }, name))
        }
        XCTAssertEqual(try facts(.crate, "bincode"), ["Version 1.3.3", "Licence: MIT", "Used by every core"])
        XCTAssertEqual(try facts(.crate, "chd"), ["Version 0.3.4", "Licence: BSD-3-Clause", "Used by Kumquat"])
        let miniz = try facts(.crate, "miniz_oxide")
        XCTAssertEqual(miniz.first, "Versions 0.8.9, 0.9.1")
        XCTAssertEqual(miniz[1], "Licence: MIT OR Zlib OR Apache-2.0, used under MIT")
        XCTAssertEqual(try facts(.core, "Starfruit"), ["Version 1.0.0", "Licence: MIT"], "a core has no used-by line")
        XCTAssertEqual(try facts(.std, "Rust standard library"), ["Licence: MIT OR Apache-2.0, used under MIT"])
    }
}
