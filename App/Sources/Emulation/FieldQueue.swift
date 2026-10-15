import Foundation
import os

/// The frame queue's finished frames (UI-SPEC §7): each slot holds one frame's picture and the
/// audio the core produced while running it, so the presenter shows the picture and feeds its
/// sound together.
///
/// One producer (the emulation thread) and one consumer (the presenter). The queue has
/// `depth + 1` slots, preallocated at the core's largest frame, and the producer only fills one
/// while fewer than `depth` frames wait, so the slot it fills is never one the presenter reads.
final class FieldQueue: @unchecked Sendable {
    /// One finished frame.
    final class Slot {
        fileprivate(set) var pixels: [UInt8]
        fileprivate(set) var width = 0
        fileprivate(set) var height = 0
        /// Interleaved stereo Int16; `audioFrames` of it are this frame's.
        fileprivate(set) var audio: [Int16]
        fileprivate(set) var audioFrames = 0
        /// The rumble motor was running when this frame finished (N64; UI-SPEC §21: the motor
        /// follows the frame being shown).
        var rumble = false

        init(pixelCapacity: Int, audioCapacity: Int) {
            pixels = [UInt8](repeating: 0, count: pixelCapacity)
            audio = [Int16](repeating: 0, count: audioCapacity * 2)
        }

        /// Copies a frame's picture in (emulation thread, while the slot is the producer's).
        func setPicture(_ src: UnsafePointer<UInt8>, width: Int, height: Int) {
            let count = width * height * 4
            if pixels.count < count { pixels = [UInt8](repeating: 0, count: count) }
            pixels.withUnsafeMutableBufferPointer { $0.baseAddress!.update(from: src, count: count) }
            self.width = width
            self.height = height
        }

        /// Starts this frame's audio afresh.
        func clearAudio() {
            audioFrames = 0
        }

        /// Appends `frames` stereo frames of audio, growing the buffer if a frame runs long.
        func appendAudio(_ src: UnsafePointer<Int16>, frames: Int) {
            let needed = (audioFrames + frames) * 2
            if audio.count < needed { audio += [Int16](repeating: 0, count: needed - audio.count) }
            audio.withUnsafeMutableBufferPointer { ($0.baseAddress! + audioFrames * 2).update(from: src, count: frames * 2) }
            audioFrames += frames
        }
    }

    let depth: Int
    private let slots: [Slot]
    private var head = 0
    private var waiting = 0
    private let lock = OSAllocatedUnfairLock()

    /// `pixelCapacity` in bytes (the core's max frame, RGBA); `audioCapacity` in stereo frames.
    init(depth: Int, pixelCapacity: Int, audioCapacity: Int = 2048) {
        precondition(depth > 0)
        self.depth = depth
        slots = (0...depth).map { _ in Slot(pixelCapacity: pixelCapacity, audioCapacity: audioCapacity) }
    }

    /// Finished frames waiting to be shown.
    var count: Int { lock.withLockUnchecked { waiting } }

    /// True while the producer may run another frame (fewer than `depth` wait).
    var hasRoom: Bool { lock.withLockUnchecked { waiting < depth } }

    /// Producer: the slot to fill next. It isn't the presenter's until `push`. Only valid while
    /// `hasRoom`.
    func nextSlot() -> Slot {
        lock.withLockUnchecked { slots[(head + waiting) % slots.count] }
    }

    /// Producer: hands the slot from `nextSlot` to the presenter.
    func push() {
        lock.withLockUnchecked { waiting = min(waiting + 1, slots.count) }
    }

    /// Consumer: the oldest frame, removed once `body` returns. False when nothing waits.
    @discardableResult
    func pop(_ body: (Slot) -> Void) -> Bool {
        lock.withLockUnchecked {
            guard waiting > 0 else { return false }
            body(slots[head])
            head = (head + 1) % slots.count
            waiting -= 1
            return true
        }
    }

    /// Drops every waiting frame (a state load, a reset or the start of a rewind: they belong to
    /// the old timeline). Producer side, between frames.
    func clear() {
        lock.withLockUnchecked { waiting = 0 }
    }
}
