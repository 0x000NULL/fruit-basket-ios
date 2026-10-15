import XCTest
@testable import FruitBasket

final class OverlayLayoutTests: XCTestCase {
    // iPhone 15: 393x852 pt, Dynamic Island.
    private let portraitSize = CGSize(width: 393, height: 852)
    private let portraitSafe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (59, 0, 34, 0)
    private let landscapeSize = CGSize(width: 852, height: 393)
    private let cutoutLeft: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (0, 59, 21, 0)
    private let cutoutRight: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) = (0, 0, 21, 59)

    private func item(_ layout: OverlayLayout, _ control: OverlayControl) -> OverlayItem {
        layout.items.first { $0.control == control }!
    }

    // MARK: D-pad

    func testDpadCardinalsDiagonalsAndDeadZone() {
        let pad = CGRect(x: 0, y: 0, width: 150, height: 150)
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 140, y: 75)), .right)
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 75, y: 5)), .up)
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 10, y: 75)), .left)
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 75, y: 145)), .down)
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 140, y: 10)), [.up, .right])
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 10, y: 140)), [.down, .left])
        XCTAssertEqual(OverlayLayout.directions(from: pad, to: CGPoint(x: 77, y: 76)), [], "centre dead zone")
    }

    func testDpadThumbKeepsSteeringPastTheEdge() {
        let layout = OverlayLayout.make(fruit: .strawberry, size: portraitSize, safe: portraitSafe)
        let pad = item(layout, .dpad).frame
        let farRight = CGPoint(x: pad.maxX + 40, y: pad.midY)
        XCTAssertEqual(layout.mask(for: [OverlayTouch(point: farRight, startedOnDpad: true)]), .right)
        XCTAssertNotEqual(layout.mask(for: [OverlayTouch(point: farRight, startedOnDpad: false)]), .right)
    }

    // MARK: Buttons

    func testButtonsHitAndMultiTouchUnion() {
        let layout = OverlayLayout.make(fruit: .strawberry, size: portraitSize, safe: portraitSafe)
        let a = item(layout, .button(.a)).frame.center
        let b = item(layout, .button(.b)).frame.center
        let l = item(layout, .button(.l)).frame.center
        let mask = layout.mask(for: [a, b, l].map { OverlayTouch(point: $0, startedOnDpad: false) })
        XCTAssertEqual(mask, [.a, .b, .l])
    }

    func testSlopCountsANearMiss() {
        let layout = OverlayLayout.make(fruit: .strawberry, size: portraitSize, safe: portraitSafe)
        let start = item(layout, .button(.start)).frame
        XCTAssertEqual(layout.control(at: CGPoint(x: start.midX, y: start.maxY + 5)), .button(.start))
        XCTAssertNil(layout.control(at: CGPoint(x: portraitSize.width / 2, y: 200)), "picture area is not a control")
    }

    /// Mulberry-Play: four faces in a diamond, X north, A east, B south, Y west.
    func testSNESFaceDiamond() {
        for (size, safe) in [(portraitSize, portraitSafe), (landscapeSize, cutoutLeft)] {
            let layout = OverlayLayout.make(fruit: .mulberry, size: size, safe: safe)
            let x = item(layout, .button(.x)).frame, a = item(layout, .button(.a)).frame
            let b = item(layout, .button(.b)).frame, y = item(layout, .button(.y)).frame
            XCTAssertEqual(x.midX, b.midX, accuracy: 0.5)
            XCTAssertEqual(y.midY, a.midY, accuracy: 0.5)
            XCTAssertLessThan(x.midY, a.midY)
            XCTAssertGreaterThan(b.midY, a.midY)
            XCTAssertLessThan(y.midX, x.midX)
            XCTAssertGreaterThan(a.midX, x.midX)
            let mask = layout.mask(for: [x, y, item(layout, .button(.l)).frame].map { OverlayTouch(point: $0.center, startedOnDpad: false) })
            XCTAssertEqual(mask, [.x, .y, .l])
        }
    }

    /// Coconut (UI-SPEC §15): one Fire button on bit A, Select and Reset on Select and Start,
    /// and no control for the console switches (L, R, X), which only Pause flips.
    func testCoconutHasOneFireButtonAndNoSwitches() {
        for (size, safe) in [(portraitSize, portraitSafe), (landscapeSize, cutoutLeft)] {
            let layout = OverlayLayout.make(fruit: .coconut, size: size, safe: safe)
            let buttons = layout.items.compactMap { item -> InputMask? in
                if case .button(let bit) = item.control { return bit }
                return nil
            }
            XCTAssertEqual(Set(buttons.map(\.rawValue)), Set([InputMask.a, .select, .start].map(\.rawValue)))
            XCTAssertEqual(item(layout, .button(.a)).label, "Fire")
            XCTAssertEqual(item(layout, .button(.start)).label, "Reset")
            XCTAssertNotNil(layout.dpad)
        }
    }

    func testTurboTogglesAreNotInputBits() {
        let layout = OverlayLayout.make(fruit: .crabapple, size: portraitSize, safe: portraitSafe)
        let turboA = item(layout, .turbo(.a)).frame.center
        XCTAssertEqual(layout.control(at: turboA), .turbo(.a))
        XCTAssertEqual(layout.mask(for: [OverlayTouch(point: turboA, startedOnDpad: false)]), [])
    }

    // MARK: Placement

    func testEveryLayoutStaysOnScreenWithoutOverlaps() {
        let cases: [(Fruit, CGSize, (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat))] = [
            (.strawberry, portraitSize, portraitSafe), (.crabapple, portraitSize, portraitSafe),
            (.strawberry, landscapeSize, cutoutLeft), (.crabapple, landscapeSize, cutoutRight),
            (.olive, portraitSize, portraitSafe), (.olive, landscapeSize, cutoutLeft),
            (.mulberry, portraitSize, portraitSafe), (.mulberry, landscapeSize, cutoutLeft),
            (.pear, portraitSize, portraitSafe), (.pear, landscapeSize, cutoutLeft),
            (.fig, portraitSize, portraitSafe), (.fig, landscapeSize, cutoutLeft),
            (.coconut, portraitSize, portraitSafe), (.coconut, landscapeSize, cutoutLeft),
            (.kiwi, portraitSize, portraitSafe), (.kiwi, landscapeSize, cutoutLeft),
            (.cherry, portraitSize, portraitSafe), (.cherry, landscapeSize, cutoutLeft),
            (.durian, portraitSize, portraitSafe), (.durian, landscapeSize, cutoutLeft),
            (.plum, portraitSize, portraitSafe), (.plum, landscapeSize, cutoutLeft),
            (.kumquat, portraitSize, portraitSafe), (.kumquat, landscapeSize, cutoutLeft),
            (.starfruit, portraitSize, portraitSafe), (.starfruit, landscapeSize, cutoutLeft),
        ]
        for (fruit, size, safe) in cases {
            // Kiwi and Plum are checked with their 6-button rows too.
            for sixButton in fruit == .kiwi || fruit == .plum ? [false, true] : [false] {
                let layout = OverlayLayout.make(fruit: fruit, size: size, safe: safe, sixButton: sixButton)
                let screen = CGRect(origin: .zero, size: size)
                for (i, a) in layout.items.enumerated() {
                    XCTAssertTrue(screen.contains(a.frame), "\(fruit) \(a.label) off screen: \(a.frame)")
                    for b in layout.items[(i + 1)...] {
                        XCTAssertFalse(a.frame.intersects(b.frame), "\(fruit) \(a.label) overlaps \(b.label)")
                    }
                }
            }
        }
    }

    /// UI-SPEC 1.3: whichever side the cutout is on, nothing sits inside it, and the layout is
    /// the same both ways round.
    func testLandscapeClearsTheCutoutOnEitherSide() {
        for fruit in Fruit.allCases {
            let left = OverlayLayout.make(fruit: fruit, size: landscapeSize, safe: cutoutLeft)
            let right = OverlayLayout.make(fruit: fruit, size: landscapeSize, safe: cutoutRight)
            for item in left.items {
                XCTAssertGreaterThanOrEqual(item.frame.minX, 59, "\(fruit) \(item.label)")
                XCTAssertLessThanOrEqual(item.frame.maxX, landscapeSize.width - 59, "\(fruit) \(item.label)")
            }
            XCTAssertEqual(left.items.map(\.frame), right.items.map(\.frame), "\(fruit)")
        }
    }

    /// Portrait leaves room above the controls for the picture at 4x on @3x (UI-SPEC 1.4).
    func testPortraitLeavesRoomForTheIntegerPicture() {
        let cases: [(Fruit, CGSize)] = [
            (.strawberry, CGSize(width: 240, height: 160)),
            (.crabapple, CGSize(width: 256, height: 240)),
            (.olive, CGSize(width: 160, height: 144)),
            (.mulberry, CGSize(width: 256, height: 224)),
            // Pear: both DS screens stacked, 4x = 512 pt tall.
            (.pear, CGSize(width: 256, height: 384)),
        ]
        for (fruit, native) in cases {
            let layout = OverlayLayout.make(fruit: fruit, size: portraitSize, safe: portraitSafe)
            let regionHeight = portraitSize.height - portraitSafe.bottom - layout.reservedBottom - (portraitSafe.top + 44)
            let fit = PictureLayout.fit(native: (Int(native.width), Int(native.height)),
                                        in: CGSize(width: portraitSize.width * 3, height: regionHeight * 3), mode: .integer)
            XCTAssertGreaterThanOrEqual(fit.scale, 4, "\(fruit) region \(regionHeight) pt")
        }
    }
}
