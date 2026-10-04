import Foundation
import QuartzCore
import os

/// Runs one core on its own thread, paced by a CADisplayLink on that thread's run loop.
///
/// Each display tick runs as many core frames as the elapsed time owes at the core's exact rate
/// (`FbInfo.fps_num / fps_den`: GBA 59.73 Hz, NES NTSC 60.10 Hz, PAL/Dendy 50.01 Hz), so a
/// 120 Hz display runs about one core frame every other tick. After each frame it drains
/// `audio_read` into the audio ring and publishes the picture to the `FrameStore`.
///
/// Everything that touches the core happens on the loop thread. Other threads talk to it
/// through `setInput`, `paused`, `fastForward` and `perform`.
final class EmulationLoop: NSObject, @unchecked Sendable {
    let core: any FruitCore
    let frames = FrameStore()
    let audio: AudioRing

    // Shared holds closures (not Sendable), hence the unchecked lock API throughout.
    private let state = OSAllocatedUnfairLock(uncheckedState: Shared())
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var owed: Double = 0 // core frames owed
    private var frameCount: UInt64 = 0 // core frames run (loop thread)
    private let scratch: UnsafeMutablePointer<Int16>
    private static let scratchFrames = 1024
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "loop")

    /// Called on the loop thread after a core error (the core is poisoned after FB_ERR_PANIC).
    var onError: ((CoreError) -> Void)?

    private struct Shared {
        var input: [InputMask] = [[], []]
        /// Port-1 buttons that auto-fire while held (NES Turbo toggles).
        var turbo: InputMask = []
        var paused = false
        var fastForward = false
        var jobs: [(any FruitCore) -> Void] = []
    }

    init(core: any FruitCore, audio: AudioRing) {
        self.core = core
        self.audio = audio
        scratch = .allocate(capacity: Self.scratchFrames * 2)
        super.init()
    }

    deinit {
        scratch.deallocate()
    }

    // MARK: Control (any thread)

    func setInput(_ mask: InputMask, port: Int = 0) {
        state.withLockUnchecked { if port < $0.input.count { $0.input[port] = mask } }
    }

    /// Buttons on port 1 that auto-fire while held: pressed for 2 frames, released for 2
    /// (15 presses a second at 60 Hz).
    func setTurbo(_ mask: InputMask) {
        state.withLockUnchecked { $0.turbo = mask }
    }

    var paused: Bool {
        get { state.withLockUnchecked { $0.paused } }
        set { state.withLockUnchecked { $0.paused = newValue } }
    }

    /// 2x: two core frames per owed frame, extra audio dropped.
    var fastForward: Bool {
        get { state.withLockUnchecked { $0.fastForward } }
        set { state.withLockUnchecked { $0.fastForward = newValue } }
    }

    /// Runs `job` on the loop thread before the next frame (save/load state, SRAM, reset...).
    func perform(_ job: @escaping (any FruitCore) -> Void) {
        state.withLockUnchecked { $0.jobs.append(job) }
    }

    func start() {
        guard thread == nil else { return }
        let ready = DispatchSemaphore(value: 0)
        let t = Thread { [weak self] in self?.threadMain(ready: ready) }
        t.name = "FruitBasket.emulation"
        t.qualityOfService = .userInteractive
        thread = t
        t.start()
        // `stop()` needs the thread's run loop; don't return before it exists.
        ready.wait()
    }

    /// Runs any jobs still queued (e.g. the final `.sav` write), then stops the display link and
    /// lets the thread exit. The core is not touched afterwards.
    func stop() {
        guard let runLoop else { return }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
            guard let self else { return }
            let jobs = state.withLockUnchecked { s -> [(any FruitCore) -> Void] in
                defer { s.jobs.removeAll() }
                return s.jobs
            }
            for job in jobs { job(core) }
            link?.invalidate()
            link = nil
            CFRunLoopStop(CFRunLoopGetCurrent())
        }
        CFRunLoopWakeUp(runLoop)
        self.runLoop = nil
        thread = nil
    }

    // MARK: Loop thread

    private func threadMain(ready: DispatchSemaphore) {
        runLoop = CFRunLoopGetCurrent()
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        let fps = Float(core.info.fps)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: fps, maximum: 120, preferred: fps)
        link.add(to: .current, forMode: .common)
        self.link = link
        ready.signal()
        CFRunLoopRun()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let shared = state.withLockUnchecked { s -> Shared in
            let copy = s
            s.jobs.removeAll()
            return copy
        }
        for job in shared.jobs { job(core) }

        let now = link.targetTimestamp
        defer { lastTimestamp = now }
        guard lastTimestamp > 0, !shared.paused else {
            owed = 0
            return
        }
        // Owe frames for the elapsed time; never more than 3 per tick (after a hitch, drop time
        // instead of spiralling).
        owed = min(owed + (now - lastTimestamp) * core.info.fps, 3)
        var toRun = Int(owed)
        owed -= Double(toRun)
        if shared.fastForward { toRun *= 2 }
        guard toRun > 0 else { return }

        for i in 0..<toRun {
            applyInput(shared)
            frameCount &+= 1
            do {
                try core.runFrame()
            } catch let error as CoreError {
                log.error("run_frame: \(String(describing: error))")
                paused = true
                onError?(error)
                return
            } catch {
                return
            }
            // In fast-forward only every other frame's audio is kept.
            drainAudio(keep: !shared.fastForward || i % 2 == 0)
        }
        frames.publish(core.framebuffer, width: core.info.width, height: core.info.height)
        // Cap latency at ~100 ms if the device fell behind.
        audio.trim(keep: Int(AudioOutput.sampleRate) / 10)
    }

    /// Sets every port's mask for the next frame, with turbo buttons released on alternate
    /// frame pairs.
    private func applyInput(_ shared: Shared) {
        for port in 0..<min(core.info.ports, shared.input.count) {
            var mask = shared.input[port]
            if port == 0, (frameCount / 2) % 2 == 1 { mask.subtract(shared.turbo) }
            core.setInput(port: port, mask: mask)
        }
    }

    private func drainAudio(keep: Bool) {
        while true {
            let n = core.readAudio(into: scratch, maxFrames: Self.scratchFrames)
            if keep, n > 0 { audio.write(scratch, frames: n) }
            if n < Self.scratchFrames { break }
        }
    }
}
