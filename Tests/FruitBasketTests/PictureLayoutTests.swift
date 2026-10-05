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

    /// UI-SPEC 4.2: in landscape the integer scale is the largest that clears the controls.
    /// iPhone 15 (852x393 pt @3x, 59 pt cutout inset): GBA 6x, NES 4x, SNES 4x (the mock's 5x
    /// needs 427 pt between the d-pad and the face buttons; they leave 398).
    func testLandscapeIntegerScaleClearsTheControls() {
        let size = CGSize(width: 852, height: 393)
        let safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (0, 59, 21, 0)
        let safeRect = CGRect(x: 59, y: 0, width: 852 - 118, height: 393 - 21)
        // Olive: 7x (the mock's 8x ignored the cutout inset, as GBA's 7x did). Mulberry: 4x.
        let cases: [(Fruit, (Int, Int), Int)] = [(.strawberry, (240, 160), 6), (.crabapple, (256, 240), 4), (.olive, (160, 144), 7), (.mulberry, (256, 224), 4)]
        for (fruit, native, expected) in cases {
            let overlay = OverlayLayout.make(fruit: fruit, size: size, safe: safe)
            let region = overlay.clearRegion(in: safeRect, screenWidth: size.width)
            let fit = PictureLayout.fit(native: native, in: CGSize(width: region.width * 3, height: region.height * 3), mode: .integer)
            XCTAssertEqual(fit.scale, expected, "\(fruit) region \(region)")
            // The picture, centred in the region, touches no control.
            let picture = CGRect(x: region.minX + fit.rect.minX / 3, y: region.minY + fit.rect.minY / 3,
                                 width: fit.rect.width / 3, height: fit.rect.height / 3)
            for item in overlay.items {
                XCTAssertFalse(picture.intersects(item.frame), "\(fruit): \(item.label) covers the picture")
            }
        }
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
