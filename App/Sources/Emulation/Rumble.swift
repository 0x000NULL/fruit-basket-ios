import CoreHaptics
import GameController
import os

/// The N64 Rumble Pak's motor on a real motor (UI-SPEC §21): the connected controller's haptics
/// when it has them, otherwise the phone's, and the phone only while Settings › Play › "Haptics
/// on touch controls" is on. One continuous event runs while the motor does.
///
/// Main thread. `update(_:)` is called often (each tick of GameSession's rumble timer) with
/// whether the frame on screen has the motor running; it only starts or stops the player when
/// that changes.
final class Rumble {
    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?
    /// The engine belongs to this controller (nil: the phone's).
    private var engineController: GCController?
    private var on = false
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "rumble")

    /// The UserDefaults key of Settings › Play › "Haptics on touch controls" (default on).
    static let phoneHapticsKey = "controlHaptics"

    func update(_ running: Bool) {
        guard running != on else { return }
        on = running
        if running { start() } else { stopPlayer() }
    }

    /// Stops the motor and lets the engine go (Pause, quit).
    func stop() {
        on = false
        stopPlayer()
        engine?.stop()
        engine = nil
        engineController = nil
    }

    private func start() {
        guard let engine = currentEngine() else { return }
        do {
            if player == nil {
                let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.7),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
                ], relativeTime: 0, duration: 30)
                player = try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
            }
            try engine.start()
            try player?.start(atTime: CHHapticTimeImmediate)
        } catch {
            log.error("rumble: \(error.localizedDescription, privacy: .public)")
            self.engine = nil
            player = nil
        }
    }

    private func stopPlayer() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
    }

    /// The controller's engine if a connected gamepad has haptics, else the phone's (when the
    /// setting allows and the hardware has one). Rebuilt when the controller changes.
    private func currentEngine() -> CHHapticEngine? {
        let pad = GCController.controllers().first { ConnectionPolicy.counts($0) && $0.haptics != nil }
        if let engine, engineController === pad { return engine }
        stopPlayer()
        engine?.stop()
        engine = nil
        player = nil
        engineController = pad
        if let pad {
            engine = pad.haptics?.createEngine(withLocality: .default)
        } else if UserDefaults.standard.object(forKey: Self.phoneHapticsKey) as? Bool ?? true,
                  CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
        }
        engine?.isAutoShutdownEnabled = true
        return engine
    }
}
