import Foundation
import os

/// The latest RGBA picture, handed from the emulation thread to the renderer.
///
/// The core's framebuffer pointer is only valid until its next `run_frame`, so the emulation
/// thread copies each finished frame here (240x160x4 = 150 KB, 256x240x4 = 240 KB) and the
/// Metal view uploads the newest one when it draws.
final class FrameStore: @unchecked Sendable {
    private var pixels: [UInt8] = []
    private(set) var width = 0
    private(set) var height = 0
    private var generation: UInt64 = 0
    private let lock = OSAllocatedUnfairLock()

    /// Emulation thread.
    func publish(_ src: UnsafePointer<UInt8>, width: Int, height: Int) {
        let count = width * height * 4
        lock.withLockUnchecked {
            if pixels.count != count { pixels = [UInt8](repeating: 0, count: count) }
            pixels.withUnsafeMutableBufferPointer { $0.baseAddress!.update(from: src, count: count) }
            self.width = width
            self.height = height
            generation &+= 1
        }
    }

    /// Render thread. Calls `body` with the newest picture if it is newer than `since`, and
    /// returns its generation.
    func read(
        since: UInt64,
        _ body: (UnsafePointer<UInt8>, _ width: Int, _ height: Int) -> Void
    ) -> UInt64 {
        lock.withLockUnchecked {
            guard generation != since, width > 0 else { return since }
            pixels.withUnsafeBufferPointer { body($0.baseAddress!, width, height) }
            return generation
        }
    }
}
