import SwiftUI
import XCTest
@testable import FruitBasket

final class ThemeTests: XCTestCase {
    func testBundledFontsAreRegistered() {
        for name in Typography.bundledFontNames {
            XCTAssertNotNil(UIFont(name: name, size: 12), "\(name) is not registered (UIAppFonts in project.yml)")
        }
    }

    func testDisplayTokenUsesArchivoAtWidth72() {
        let font = Typography.baseFont(TypeScale.nameM)
        XCTAssertTrue(font.familyName.hasPrefix("Archivo"), font.familyName)
        XCTAssertEqual(font.pointSize, 22)
    }

    func testDisplayStylesStopGrowingAt130Percent() {
        let huge = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let title = Typography.uiFont(TypeScale.titleXl, traits: huge)
        XCTAssertLessThanOrEqual(title.pointSize, 40 * Typography.displayScaleCap + 0.01)
        let pixel = Typography.uiFont(TypeScale.ingame, traits: huge)
        XCTAssertEqual(pixel.pointSize, 8)
    }

    func testTokenValuesMatchTheSpec() {
        XCTAssertEqual(Palette.bg.paper, RGBA(0xF4EFE3))
        XCTAssertEqual(Palette.bg.night, RGBA(0x141414))
        XCTAssertEqual(Palette.onSeed.night, RGBA(0xF4EFE3), "Night badge uses on-seed (UI-SPEC 1.1)")
        XCTAssertEqual(Spacing.s16, 16)
        XCTAssertEqual(Control.c44, 44)
        XCTAssertEqual(Border.heavy, 3)
        XCTAssertEqual(Palette.covers.count, 12)
    }

    func testCoverColourIsStablePerTitle() {
        XCTAssertEqual(Ink.cover(for: "Advance Wars"), Ink.cover(for: "Advance Wars"))
    }
}
