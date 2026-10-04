import Foundation
import os

/// Single-producer / single-consumer ring of interleaved stereo Int16 frames.
///
/// The emulation thread writes (after each `run_frame`, per CORE-ABI cores are single-threaded);
/// the audio render thread reads. The reader only ever *tries* the lock, and plays silence for
/// that buffer when it is contended, so the render thread never blocks.
final class AudioRing: @unchecked Sendable {
    let capacityFrames: Int
    private let storage: UnsafeMutablePointer<Int16>
    private var readIndex = 0 // in frames
    private var count = 0 // in frames
    private let lock: UnsafeMutablePointer<os_unfair_lock>

    init(capacityFrames: Int) {
        self.capacityFrames = capacityFrames
        storage = .allocate(capacity: capacityFrames * 2)
        storage.initialize(repeating: 0, count: capacityFrames * 2)
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
    }

    deinit {
        storage.deallocate()
        lock.deallocate()
    }

    /// Frames currently buffered (approximate; for latency control).
    var bufferedFrames: Int {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        return count
    }

    /// Producer. Appends up to the free space and drops the rest (newest).
    @discardableResult
    func write(_ src: UnsafePointer<Int16>, frames: Int) -> Int {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        let n = min(frames, capacityFrames - count)
        var writeIndex = (readIndex + count) % capacityFrames
        var done = 0
        while done < n {
            let chunk = min(n - done, capacityFrames - writeIndex)
            (storage + writeIndex * 2).update(from: src + done * 2, count: chunk * 2)
            writeIndex = (writeIndex + chunk) % capacityFrames
            done += chunk
        }
        count += n
        return n
    }

    /// Producer. Throws away buffered frames beyond `keep` (oldest first), to cap latency.
    func trim(keep: Int) {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        if count > keep {
            readIndex = (readIndex + count - keep) % capacityFrames
            count = keep
        }
    }

    /// Consumer (audio thread). Fills `left`/`right` with up to `frames` frames as Float in
    /// [-1, 1] and zero-fills the rest. Never blocks.
    func read(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        guard os_unfair_lock_trylock(lock) else {
            left.update(repeating: 0, count: frames)
            right.update(repeating: 0, count: frames)
            return
        }
        let n = min(frames, count)
        for i in 0..<n {
            let f = (readIndex + i) % capacityFrames
            left[i] = Float(storage[f * 2]) / 32768
            right[i] = Float(storage[f * 2 + 1]) / 32768
        }
        readIndex = (readIndex + n) % capacityFrames
        count -= n
        os_unfair_lock_unlock(lock)
        if n < frames {
            (left + n).update(repeating: 0, count: frames - n)
            (right + n).update(repeating: 0, count: frames - n)
        }
    }
}
