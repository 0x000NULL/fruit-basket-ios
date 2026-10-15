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
///
/// **The frame queue** (UI-SPEC §7), for a fruit that opts in (`queueDepth > 0`): the loop thread
/// runs free instead, a frame whenever fewer than `queueDepth` finished frames wait in `queue`
/// (each with its own audio), and a separate presenter thread's display link takes one per owed
/// tick, publishes its picture and only then writes its audio. A heavy frame is absorbed by the
/// lead. Jobs still run on the loop thread, between two frames.
final class EmulationLoop: NSObject, @unchecked Sendable {
    let core: any FruitCore
    let frames = FrameStore()
    let audio: AudioRing
    /// Frames the emulation may run ahead of the display; 0 is the lockstep loop.
    let queueDepth: Int
    /// The finished frames (queued mode only).
    private let queue: FieldQueue?

    // Shared holds closures (not Sendable), hence the unchecked lock API throughout.
    private let state = OSAllocatedUnfairLock(uncheckedState: Shared())
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var owed: Double = 0 // core frames owed
    private var frameCount: UInt64 = 0 // core frames run (loop thread)
    /// Queued mode: the presenter's thread, its run loop and display link.
    private var presenterThread: Thread?
    private var presenterRunLoop: CFRunLoop?
    /// Queued mode: wakes the loop thread (a job, a frame shown, unpause, stop). `wakePending`
    /// is guarded by `wake`, so a wake that comes before the loop waits isn't lost.
    private let wake = NSCondition()
    private var wakePending = false
    /// Queued mode, loop thread: whether the last frame run was a rewind step.
    private var wasRewinding = false
    /// Rewind snapshots, when recording (loop thread only).
    private var rewind: RewindRing?
    private static let rewindInterval: UInt64 = 2
    private let scratch: UnsafeMutablePointer<Int16>
    private static let scratchFrames = 1024
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "loop")
    /// Whether the frame on screen had the rumble motor running (N64 Rumble Pak). Read on the
    /// loop thread after each frame and carried with it through the queue (UI-SPEC §21).
    private let rumbleShown = OSAllocatedUnfairLock(initialState: false)

    /// Called on the loop thread after a core error (the core is poisoned after FB_ERR_PANIC).
    var onError: ((CoreError) -> Void)?

    private struct Shared {
        var input: [InputMask] = [[], []]
        /// Port-1 buttons that auto-fire while held (NES Turbo toggles).
        var turbo: InputMask = []
        var paused = false
        var fastForward = false
        /// Rewind held: step back through the ring instead of running forward.
        var rewinding = false
        /// Emulated frames the rewind ring covers, for "last N seconds kept".
        var rewindFrames = 0
        var jobs: [(any FruitCore) -> Void] = []
        /// Queued mode: the loop thread runs its last jobs and exits.
        var stopping = false
    }

    /// `queueDepth` > 0 runs the frame queue (UI-SPEC §7) with that lead; 0 is lockstep.
    init(core: any FruitCore, audio: AudioRing, queueDepth: Int = 0) {
        self.core = core
        self.audio = audio
        self.queueDepth = max(queueDepth, 0)
        if queueDepth > 0 {
            let display = core.display
            queue = FieldQueue(depth: queueDepth, pixelCapacity: max(display.maxWidth * display.maxHeight, 1) * 4)
        } else {
            queue = nil
        }
        scratch = .allocate(capacity: Self.scratchFrames * 2)
        super.init()
    }

    deinit {
        scratch.deallocate()
    }

    // MARK: Control (any thread)

    /// The frame on screen had the rumble motor running.
    var rumbling: Bool { rumbleShown.withLock { $0 } }

    private func showRumble(_ on: Bool) {
        rumbleShown.withLock { $0 = on }
    }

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
        set {
            state.withLockUnchecked { $0.paused = newValue }
            wakeLoop()
        }
    }

    /// 2x: two core frames per owed frame, extra audio dropped.
    var fastForward: Bool {
        get { state.withLockUnchecked { $0.fastForward } }
        set { state.withLockUnchecked { $0.fastForward = newValue } }
    }

    /// While true, each owed frame steps back one snapshot instead of running forward.
    var rewinding: Bool {
        get { state.withLockUnchecked { $0.rewinding } }
        set {
            state.withLockUnchecked { $0.rewinding = newValue }
            wakeLoop()
        }
    }

    /// Seconds of play the rewind ring currently holds.
    var rewindSecondsKept: Double {
        Double(state.withLockUnchecked { $0.rewindFrames }) / core.info.fps
    }

    /// Starts (with a byte budget) or stops recording rewind snapshots.
    func setRewindRecording(budgetBytes: Int?) {
        perform { [weak self] _ in
            guard let self else { return }
            rewind = budgetBytes.map { RewindRing(budgetBytes: $0) }
            publishRewindFrames()
        }
    }

    /// Drops every snapshot (after loading a state or a reset, the ring's past is stale).
    /// Loop thread only: call it from inside a `perform` job.
    func clearRewindOnLoopThread() {
        rewind?.clear()
        publishRewindFrames()
    }

    private func publishRewindFrames() {
        let frames = (rewind?.count ?? 0) * Int(Self.rewindInterval)
        state.withLockUnchecked { $0.rewindFrames = frames }
    }

    /// Drops the frames waiting in the queue: after a state load or a reset their picture and
    /// sound belong to the old timeline. Loop thread only (a `perform` job); a no-op in lockstep.
    func flushQueueOnLoopThread() {
        queue?.clear()
    }

    /// Runs `job` on the loop thread now and waits for it (up to `timeout`), even when the
    /// display link isn't firing (the app is going to the background). Returns false on timeout
    /// or if the loop isn't running. Don't call it from the loop thread.
    @discardableResult
    func performSync(timeout: TimeInterval = 2, _ job: @escaping (any FruitCore) -> Void) -> Bool {
        let done = DispatchSemaphore(value: 0)
        if queue != nil {
            guard thread != nil else { return false }
            perform { core in
                job(core)
                done.signal()
            }
            return done.wait(timeout: .now() + timeout) == .success
        }
        guard let runLoop else { return false }
        let core = core
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) {
            job(core)
            done.signal()
        }
        CFRunLoopWakeUp(runLoop)
        return done.wait(timeout: .now() + timeout) == .success
    }

    /// Runs `job` on the loop thread before the next frame (save/load state, SRAM, reset...).
    func perform(_ job: @escaping (any FruitCore) -> Void) {
        state.withLockUnchecked { $0.jobs.append(job) }
        wakeLoop()
    }

    func start() {
        guard thread == nil else { return }
        if queue != nil {
            startQueued()
            return
        }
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
        if queue != nil {
            stopQueued()
            return
        }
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

        if shared.rewinding, let rewind {
            stepBack(rewind, steps: toRun)
            return
        }

        for i in 0..<toRun {
            applyInput(shared)
            frameCount &+= 1
            do {
                try core.runFrame()
                // A snapshot that fails just leaves a gap; it must not stop the game.
                if let rewind, frameCount % Self.rewindInterval == 0, let snapshot = try? core.saveState() {
                    rewind.push(snapshot)
                    publishRewindFrames()
                }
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
        core.publishFrame(to: frames)
        showRumble(core.rumbling)
        // Cap latency at ~100 ms if the device fell behind.
        audio.trim(keep: Int(AudioOutput.sampleRate) / 10)
    }

    /// Rewind: for each owed frame, load the newest snapshot and run one frame (no input) so the
    /// picture shows it (CORE-ABI: the framebuffer updates on run_frame). Each snapshot is two
    /// frames apart, so play runs backwards at about normal speed. The audio is discarded.
    private func stepBack(_ rewind: RewindRing, steps: Int) {
        var moved = false
        for _ in 0..<steps {
            guard let snapshot = rewind.pop() else { break }
            do {
                try core.loadState(snapshot)
                for port in 0..<core.info.ports { core.setInput(port: port, mask: []) }
                try core.runFrame()
                moved = true
            } catch {
                log.error("rewind step: \(String(describing: error))")
                rewind.clear()
                break
            }
            drainAudio(keep: false)
        }
        publishRewindFrames()
        if moved {
            core.publishFrame(to: frames)
        }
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

    /// Takes the jobs queued so far (they run on the loop thread).
    private func takeJobs() -> [(any FruitCore) -> Void] {
        state.withLockUnchecked { s -> [(any FruitCore) -> Void] in
            defer { s.jobs.removeAll() }
            return s.jobs
        }
    }
}

// MARK: - The frame queue (UI-SPEC §7)

extension EmulationLoop {
    /// Wakes the queued loop thread if it is waiting (a no-op in lockstep: nothing waits).
    fileprivate func wakeLoop() {
        wake.lock()
        wakePending = true
        wake.signal()
        wake.unlock()
    }

    /// Waits until something calls `wakeLoop` (or a short timeout, as a safety net).
    private func waitForWake() {
        wake.lock()
        while !wakePending {
            if !wake.wait(until: Date(timeIntervalSinceNow: 0.25)) { break }
        }
        wakePending = false
        wake.unlock()
    }

    fileprivate func startQueued() {
        let t = Thread { [weak self] in self?.queuedMain() }
        t.name = "FruitBasket.emulation"
        t.qualityOfService = .userInteractive
        thread = t
        t.start()

        let ready = DispatchSemaphore(value: 0)
        let p = Thread { [weak self] in self?.presenterMain(ready: ready) }
        p.name = "FruitBasket.presenter"
        p.qualityOfService = .userInteractive
        presenterThread = p
        p.start()
        // `stop()` needs the presenter's run loop; don't return before it exists.
        ready.wait()
    }

    /// The loop thread's jobs still run (the final `.sav` and memory-stick writes), then it
    /// exits; the presenter's display link stops. The core is not touched afterwards.
    fileprivate func stopQueued() {
        state.withLockUnchecked { $0.stopping = true }
        wakeLoop()
        if let presenterRunLoop {
            CFRunLoopPerformBlock(presenterRunLoop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                self?.link?.invalidate()
                self?.link = nil
                CFRunLoopStop(CFRunLoopGetCurrent())
            }
            CFRunLoopWakeUp(presenterRunLoop)
        }
        presenterRunLoop = nil
        presenterThread = nil
        thread = nil
    }

    /// The loop thread: jobs, then a frame whenever there's room in the queue, else wait.
    private func queuedMain() {
        guard let queue else { return }
        while true {
            for job in takeJobs() { job(core) }
            let shared = state.withLockUnchecked { $0 }
            if shared.stopping {
                // Jobs queued while stopping (Quit's last writes) still run.
                for job in takeJobs() { job(core) }
                return
            }
            guard !shared.paused, queue.hasRoom else {
                waitForWake()
                continue
            }
            if shared.rewinding, let rewind {
                if !wasRewinding { queue.clear() } // show the rewind at once
                wasRewinding = true
                queuedStepBack(rewind, into: queue)
                continue
            }
            wasRewinding = false
            runQueuedFrame(shared, into: queue)
        }
    }

    /// Runs one frame and queues its picture with its audio.
    private func runQueuedFrame(_ shared: Shared, into queue: FieldQueue) {
        applyInput(shared)
        frameCount &+= 1
        do {
            try core.runFrame()
            // A snapshot that fails just leaves a gap; it must not stop the game.
            if let rewind, frameCount % Self.rewindInterval == 0, let snapshot = try? core.saveState() {
                rewind.push(snapshot)
                publishRewindFrames()
            }
        } catch let error as CoreError {
            log.error("run_frame: \(String(describing: error))")
            paused = true
            onError?(error)
            return
        } catch {
            return
        }
        let slot = queue.nextSlot()
        slot.clearAudio()
        while true {
            let n = core.readAudio(into: scratch, maxFrames: Self.scratchFrames)
            if n > 0 { slot.appendAudio(scratch, frames: n) }
            if n < Self.scratchFrames { break }
        }
        let size = core.frameSize
        slot.setPicture(core.framebuffer, width: size.width, height: size.height)
        slot.rumble = core.rumbling
        queue.push()
    }

    /// Rewind in queued mode: one snapshot back per queued frame, so the presenter paces it at
    /// the display's rate. The audio is discarded. An empty ring just waits.
    private func queuedStepBack(_ rewind: RewindRing, into queue: FieldQueue) {
        guard let snapshot = rewind.pop() else {
            publishRewindFrames()
            waitForWake()
            return
        }
        do {
            try core.loadState(snapshot)
            for port in 0..<core.info.ports { core.setInput(port: port, mask: []) }
            try core.runFrame()
        } catch {
            log.error("rewind step: \(String(describing: error))")
            rewind.clear()
            publishRewindFrames()
            return
        }
        drainAudio(keep: false)
        publishRewindFrames()
        let slot = queue.nextSlot()
        slot.clearAudio()
        let size = core.frameSize
        slot.setPicture(core.framebuffer, width: size.width, height: size.height)
        slot.rumble = false
        queue.push()
    }

    private func presenterMain(ready: DispatchSemaphore) {
        presenterRunLoop = CFRunLoopGetCurrent()
        let link = CADisplayLink(target: self, selector: #selector(present(_:)))
        let fps = Float(core.info.fps)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: fps, maximum: 120, preferred: fps)
        link.add(to: .current, forMode: .common)
        self.link = link
        ready.signal()
        CFRunLoopRun()
    }

    /// The presenter: one queued frame per owed tick at the core's rate (two under
    /// fast-forward, keeping the first one's audio). Each frame's picture is published, then its
    /// audio written. An empty queue leaves the last picture up.
    @objc private func present(_ link: CADisplayLink) {
        guard let queue else { return }
        let shared = state.withLockUnchecked { (paused: $0.paused, fastForward: $0.fastForward) }
        let now = link.targetTimestamp
        defer { lastTimestamp = now }
        guard lastTimestamp > 0, !shared.paused else {
            owed = 0
            return
        }
        owed = min(owed + (now - lastTimestamp) * core.info.fps, 3)
        var toShow = Int(owed)
        owed -= Double(toShow)
        if shared.fastForward { toShow *= 2 }
        guard toShow > 0 else { return }
        var shown = false
        for i in 0..<toShow {
            let keepAudio = !shared.fastForward || i % 2 == 0
            let popped = queue.pop { slot in
                frames.publish(slot.pixels, width: slot.width, height: slot.height)
                showRumble(slot.rumble)
                if keepAudio, slot.audioFrames > 0 {
                    slot.audio.withUnsafeBufferPointer { _ = audio.write($0.baseAddress!, frames: slot.audioFrames) }
                }
            }
            guard popped else { break }
            shown = true
        }
        if shown { wakeLoop() }
        // Cap latency at ~100 ms if the device fell behind.
        audio.trim(keep: Int(AudioOutput.sampleRate) / 10)
    }
}
