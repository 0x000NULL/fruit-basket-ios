import XCTest
@testable import FruitBasket

/// UI-SPEC §1.4 numbers for iPhone 14/15 (@3x), in device pixels.
final class PictureLayoutTests: XCTestCase {
    func testGBAPortraitIs4x() {
        // 390 pt wide at @3x = 1170 px; plenty of height.
        let l = PictureLayout.fit(native: (240, 160), in: CGSize(width: 1170, height: 1200), mode: .integer)
        XCTAssertEqual(l.scale, 4)
        XCTAssertEqual(l.rect.size, CGSize(width: 960, height: 640)) // 320x213 pt
        XCTAssertEqual(l.rect.minX, 105)
    }

    func testGBALandscapeIs7x() {
        // 390 pt tall at @3x = 1170 px.
        let l = PictureLayout.fit(native: (240, 160), in: CGSize(width: 2532, height: 1170), mode: .integer)
        XCTAssertEqual(l.scale, 7)
        XCTAssertEqual(l.rect.size, CGSize(width: 1680, height: 1120)) // 560x373 pt
    }

    func testNESStays4xInLandscape() {
        // 5x = 1200 px would exceed the 1170 px height.
        let l = PictureLayout.fit(native: (256, 240), in: CGSize(width: 2532, height: 1170), mode: .integer)
        XCTAssertEqual(l.scale, 4)
        XCTAssertEqual(l.rect.size, CGSize(width: 1024, height: 960))
    }

    func testAtLeast1xWhenTooSmall() {
        let l = PictureLayout.fit(native: (256, 240), in: CGSize(width: 100, height: 100), mode: .integer)
        XCTAssertEqual(l.scale, 1)
    }

    func testFillKeepsAspectAndWholePixels() {
        let l = PictureLayout.fit(native: (240, 160), in: CGSize(width: 1170, height: 2000), mode: .fill)
        XCTAssertEqual(l.scale, 0)
        XCTAssertEqual(l.rect.width, 1170)
        XCTAssertEqual(l.rect.height, 780)
        XCTAssertEqual(l.rect.minY, l.rect.minY.rounded())
    }
}
