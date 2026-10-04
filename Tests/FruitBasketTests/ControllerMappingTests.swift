import XCTest
@testable import FruitBasket

/// UI-SPEC 4.6 default mapping.
final class ControllerMappingTests: XCTestCase {
    func testFaceButtonsByPosition() {
        var p = PadSnapshot()
        p.east = true
        XCTAssertEqual(ControllerMapping.mask(p), .a, "east (Xbox B / PS circle) is A, Nintendo layout")
        p = PadSnapshot()
        p.south = true
        XCTAssertEqual(ControllerMapping.mask(p), .b, "south (Xbox A / PS cross) is B")
    }

    func testMenuKeysAndShoulders() {
        var p = PadSnapshot()
        p.options = true
        p.leftStickClick = true
        p.leftShoulder = true
        p.rightShoulder = true
        XCTAssertEqual(ControllerMapping.mask(p), [.start, .select, .l, .r])
    }

    /// A keyboard or mouse never counts as a connected controller (it must not hide the overlay).
    func testOnlyRealGamepadsCountAsConnected() {
        XCTAssertTrue(ConnectionPolicy.counts(hasExtendedGamepad: true, productCategory: "Xbox One", vendorName: "Xbox Wireless Controller"))
        XCTAssertTrue(ConnectionPolicy.counts(hasExtendedGamepad: true, productCategory: "DualSense", vendorName: "DualSense Wireless Controller"))
        XCTAssertFalse(ConnectionPolicy.counts(hasExtendedGamepad: true, productCategory: "Keyboard", vendorName: "Keyboard"))
        XCTAssertFalse(ConnectionPolicy.counts(hasExtendedGamepad: true, productCategory: "Mouse", vendorName: nil))
        XCTAssertFalse(ConnectionPolicy.counts(hasExtendedGamepad: true, productCategory: "Generic", vendorName: "Magic Keyboard"))
        XCTAssertFalse(ConnectionPolicy.counts(hasExtendedGamepad: false, productCategory: "Siri Remote", vendorName: "Remote"))
    }

    func testDpadAndStickWithThreshold() {
        var p = PadSnapshot()
        p.dpadX = 1
        p.dpadY = 1
        XCTAssertEqual(ControllerMapping.mask(p), [.right, .up])
        p = PadSnapshot()
        p.stickX = -0.8
        p.stickY = -0.3 // under the threshold
        XCTAssertEqual(ControllerMapping.mask(p), .left)
        XCTAssertEqual(ControllerMapping.mask(PadSnapshot()), [])
    }
}
