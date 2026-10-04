import AVFoundation
import os

/// AVAudioEngine at 48 kHz stereo, fed from an `AudioRing`.
///
/// The cores' `audio_read` is called on the emulation thread (CORE-ABI: one thread per core);
/// the source node's render block only drains the ring.
final class AudioOutput {
    static let sampleRate = 48_000.0

    let ring = AudioRing(capacityFrames: Int(AudioOutput.sampleRate) / 4) // 250 ms
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "audio")

    /// `.ambient` respects the silent switch (UI-SPEC §7); Settings can pick `.playback`.
    func start(category: AVAudioSession.Category = .ambient) {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(category, mode: .default)
            try session.setPreferredSampleRate(Self.sampleRate)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
        } catch {
            log.error("audio session: \(error.localizedDescription)")
        }

        guard source == nil else { return }
        let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 2)!
        let ring = ring
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            let frames = Int(frameCount)
            guard buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self)
            else { return noErr }
            ring.read(left: l, right: r, frames: frames)
            return noErr
        }
        engine.attach(node)
        // The mixer converts to the hardware rate if it isn't 48 kHz.
        engine.connect(node, to: engine.mainMixerNode, format: format)
        source = node
        do {
            try engine.start()
        } catch {
            log.error("audio engine: \(error.localizedDescription)")
        }
    }

    func pause() {
        engine.pause()
    }

    func resume() {
        if !engine.isRunning { try? engine.start() }
    }

    func stop() {
        engine.stop()
    }
}
