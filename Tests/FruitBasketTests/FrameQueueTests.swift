import FBCore
import XCTest
@testable import FruitBasket

/// The frame queue (UI-SPEC §7): `FieldQueue`'s slots, and the queued `EmulationLoop` on a fake
/// core (no ROM), so the threading is checked without any fruit's timing.
final class FrameQueueTests: XCTestCase {
    /// A 4x4 core at 60 Hz: each frame paints its number into the first pixel and makes 800
    /// stereo frames of audio holding the same number.
    final class FakeCore: FruitCore {
        let fruit = Fruit.strawberry
        let info: CoreInfo
        private let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: 4 * 4 * 4)
        private var pendingAudio = 0
        private let lock = NSLock()
        private var _runs = 0
        private var _threads = Set<String>()
        var frameDelay: TimeInterval = 0

        init() {
            info = CoreInfo(FbInfo(width: 4, height: 4, fps_num: 60, fps_den: 1, sample_rate: 48000, ports: 1))
            pixels.initialize(repeating: 255, count: 4 * 4 * 4)
        }

        deinit { pixels.deallocate() }

        var runs: Int { lock.withLock { _runs } }
        /// The threads the core was called on (CORE-ABI: one at a time; the app uses one).
        var threads: Set<String> { lock.withLock { _threads } }

        private func note() {
            let name = Thread.current.name ?? "?"
            lock.withLock { _ = _threads.insert(name) }
        }

        func reset() throws {}

        func runFrame() throws {
            note()
            if frameDelay > 0 { Thread.sleep(forTimeInterval: frameDelay) }
            let n = lock.withLock { () -> Int in
                _runs += 1
                return _runs
            }
            pixels[0] = UInt8(truncatingIfNeeded: n)
            pendingAudio = 800
        }

        var framebuffer: UnsafePointer<UInt8> { UnsafePointer(pixels) }

        func readAudio(into out: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
            let n = min(maxFrames, pendingAudio)
            out.update(repeating: Int16(truncatingIfNeeded: runs), count: n * 2)
            pendingAudio -= n
            return n
        }

        func setInput(port: Int, mask: InputMask) {}
        var sramSize: Int { 0 }
        func readSRAM() -> Data { Data() }
        func writeSRAM(_ data: Data) throws {}
        var sramDirty: Bool { false }
        func saveState() throws -> Data { Data([1]) }
        func loadState(_ data: Data) throws {}
    }

    // MARK: FieldQueue

    func testSlotsComeOutInOrderAndTheProducerStopsAtTheDepth() {
        let queue = FieldQueue(depth: 2, pixelCapacity: 4 * 4 * 4)
        var src = [UInt8](repeating: 0, count: 4 * 4 * 4)
        for tag in [UInt8(1), 2] {
            XCTAssertTrue(queue.hasRoom)
            src[0] = tag
            let slot = queue.nextSlot()
            slot.setPicture(src, width: 4, height: 4)
            slot.clearAudio()
            slot.appendAudio([Int16(tag), Int16(tag)], frames: 1)
            queue.push()
        }
        XCTAssertFalse(queue.hasRoom, "two frames wait: the emulation waits")
        XCTAssertEqual(queue.count, 2)

        var seen: [UInt8] = []
        while queue.pop({ slot in
            seen.append(slot.pixels[0])
            XCTAssertEqual(slot.audioFrames, 1)
            XCTAssertEqual(slot.audio[0], Int16(slot.pixels[0]), "a frame's audio travels with its picture")
        }) {}
        XCTAssertEqual(seen, [1, 2])
        XCTAssertFalse(queue.pop { _ in XCTFail("empty") })
    }

    func testAFillWhileThePresenterReadsUsesAnotherSlot() {
        let queue = FieldQueue(depth: 2, pixelCapacity: 16)
        let first = queue.nextSlot()
        queue.push()
        let second = queue.nextSlot()
        XCTAssertFalse(first === second)
        queue.push()
        queue.pop { slot in XCTAssertTrue(slot === first) }
        let third = queue.nextSlot()
        XCTAssertFalse(third === second, "the slot still waiting is never refilled")
    }

    func testClearDropsWaitingFrames() {
        let queue = FieldQueue(depth: 2, pixelCapacity: 16)
        queue.push()
        queue.push()
        queue.clear()
        XCTAssertEqual(queue.count, 0)
        XCTAssertTrue(queue.hasRoom)
    }

    func testAudioGrowsPastTheFirstCapacity() {
        let slot = FieldQueue.Slot(pixelCapacity: 16, audioCapacity: 2)
        slot.appendAudio([Int16](repeating: 7, count: 10), frames: 5)
        XCTAssertEqual(slot.audioFrames, 5)
        XCTAssertEqual(slot.audio[9], 7)
        slot.clearAudio()
        XCTAssertEqual(slot.audioFrames, 0)
    }

    // MARK: The queued loop

    func testTheQueuedLoopRunsPresentsAndPauses() throws {
        let core = FakeCore()
        let ring = AudioRing(capacityFrames: 48000)
        let loop = EmulationLoop(core: core, audio: ring, queueDepth: 2)
        XCTAssertEqual(loop.queueDepth, 2)
        loop.start()
        defer { loop.stop() }

        // The presenter's display link takes frames, so the emulation keeps going.
        let ran = expectation(description: "frames ran and were shown")
        DispatchQueue.global().async {
            let deadline = Date().addingTimeInterval(10)
            while Date() < deadline, core.runs < 10 || ring.bufferedFrames == 0 { Thread.sleep(forTimeInterval: 0.02) }
            ran.fulfill()
        }
        wait(for: [ran], timeout: 15)
        XCTAssertGreaterThanOrEqual(core.runs, 10)
        XCTAssertGreaterThan(ring.bufferedFrames, 0, "shown frames fed their audio")
        var shown = 0
        _ = loop.frames.read(since: 0) { pixels, width, height in
            shown = Int(pixels[0])
            XCTAssertEqual(width, 4)
            XCTAssertEqual(height, 4)
        }
        XCTAssertGreaterThan(shown, 0, "a picture was published")
        XCTAssertLessThanOrEqual(shown, core.runs, "the picture shown is never ahead of the emulation")

        // Paused: at most the frame in flight finishes.
        loop.paused = true
        Thread.sleep(forTimeInterval: 0.1)
        let atPause = core.runs
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertLessThanOrEqual(core.runs, atPause + 1)

        // Jobs run on the loop thread, even while paused.
        var jobThread: String?
        XCTAssertTrue(loop.performSync { _ in jobThread = Thread.current.name })
        XCTAssertEqual(jobThread, "FruitBasket.emulation")
        XCTAssertEqual(core.threads, ["FruitBasket.emulation"], "the core is only ever called on the loop thread")
    }

    func testAHeavyFrameDoesNotStopTheLead() throws {
        // A frame costing 25 ms (more than a 16.7 ms refresh) still runs, and the loop keeps
        // at most 2 frames ahead: the presenter just repeats a picture meanwhile.
        let core = FakeCore()
        core.frameDelay = 0.025
        let loop = EmulationLoop(core: core, audio: AudioRing(capacityFrames: 48000), queueDepth: 2)
        loop.start()
        defer { loop.stop() }
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertGreaterThan(core.runs, 5)
        var shown = 0
        _ = loop.frames.read(since: 0) { pixels, _, _ in shown = Int(pixels[0]) }
        // The queue's 2 plus the frame in flight, plus one more that may finish between the two
        // reads.
        XCTAssertLessThanOrEqual(core.runs - shown, 4, "the emulation stays at most the queue's depth ahead")
    }

    func testStopRunsTheLastJobs() {
        let core = FakeCore()
        let loop = EmulationLoop(core: core, audio: AudioRing(capacityFrames: 4800), queueDepth: 2)
        loop.start()
        let done = expectation(description: "the last job ran")
        loop.perform { _ in done.fulfill() }
        loop.stop()
        wait(for: [done], timeout: 5)
    }

    func testOnlyFruitsOnTheQueueGetADepth() {
        let defaults = UserDefaults(suiteName: "FrameQueueTests")!
        defer { defaults.removePersistentDomain(forName: "FrameQueueTests") }
        for fruit in Fruit.allCases {
            XCTAssertEqual(FrameQueuePrefs.depth(for: fruit, defaults: defaults), fruit.usesFrameQueue ? 2 : 0, fruit.name)
        }
        defaults.set(false, forKey: FrameQueuePrefs.key)
        for fruit in Fruit.allCases {
            XCTAssertEqual(FrameQueuePrefs.depth(for: fruit, defaults: defaults), 0, "Off runs \(fruit.name) in lockstep")
        }
    }
}
