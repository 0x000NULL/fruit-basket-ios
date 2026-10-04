import XCTest
@testable import FruitBasket

final class AudioRingTests: XCTestCase {
    func testWrapsAndConvertsToFloat() {
        let ring = AudioRing(capacityFrames: 4)
        var l = [Float](repeating: 9, count: 4)
        var r = [Float](repeating: 9, count: 4)

        let a: [Int16] = [16384, -16384, 0, 32767, -32768, 0] // 3 frames
        XCTAssertEqual(a.withUnsafeBufferPointer { ring.write($0.baseAddress!, frames: 3) }, 3)
        ring.read(left: &l, right: &r, frames: 2)
        XCTAssertEqual(l[0], 0.5)
        XCTAssertEqual(r[0], -0.5)

        // 2 more frames: wraps past the end; 1 is dropped (capacity 4, 1 still buffered).
        let b: [Int16] = [1, 1, 2, 2, 3, 3, 4, 4]
        XCTAssertEqual(b.withUnsafeBufferPointer { ring.write($0.baseAddress!, frames: 4) }, 3)
        XCTAssertEqual(ring.bufferedFrames, 4)

        ring.read(left: &l, right: &r, frames: 4)
        XCTAssertEqual(l[0], -1)
        XCTAssertEqual(l[1], 1 / 32768)
        XCTAssertEqual(l[3], 3 / 32768)
        XCTAssertEqual(ring.bufferedFrames, 0)
    }

    func testUnderrunIsSilence() {
        let ring = AudioRing(capacityFrames: 8)
        var l = [Float](repeating: 9, count: 3)
        var r = [Float](repeating: 9, count: 3)
        ring.read(left: &l, right: &r, frames: 3)
        XCTAssertEqual(l, [0, 0, 0])
        XCTAssertEqual(r, [0, 0, 0])
    }

    func testTrimKeepsNewest() {
        let ring = AudioRing(capacityFrames: 8)
        let a: [Int16] = (1...6).flatMap { [Int16($0), Int16($0)] }
        _ = a.withUnsafeBufferPointer { ring.write($0.baseAddress!, frames: 6) }
        ring.trim(keep: 2)
        var l = [Float](repeating: 0, count: 2)
        var r = [Float](repeating: 0, count: 2)
        ring.read(left: &l, right: &r, frames: 2)
        XCTAssertEqual(l, [5 / 32768, 6 / 32768])
    }
}
