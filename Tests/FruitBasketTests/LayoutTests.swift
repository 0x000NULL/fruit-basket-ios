import XCTest
@testable import FruitBasket

final class LayoutTests: XCTestCase {
    /// UI-SPEC 1.3: the cutout side's inset applies to both sides, whichever way the phone turns.
    func testSymmetricInsetUsesTheLargerSide() {
        XCTAssertEqual(SymmetricInsets.horizontal(leading: 59, trailing: 0, minimum: 12), 59)
        XCTAssertEqual(SymmetricInsets.horizontal(leading: 0, trailing: 59, minimum: 12), 59)
    }

    func testSymmetricInsetHasAFloor() {
        XCTAssertEqual(SymmetricInsets.horizontal(leading: 0, trailing: 0, minimum: 12), 12)
    }

    /// UI-SPEC 4: slot thumbnails use the native aspect in both orientations (the mockup's 8:5
    /// Crabapple landscape slots were a bug).
    func testSlotAspects() {
        XCTAssertEqual(Fruit.strawberry.slotAspect, 3.0 / 2.0, accuracy: 1e-9)
        XCTAssertEqual(Fruit.crabapple.slotAspect, 16.0 / 15.0, accuracy: 1e-9)
    }
}
