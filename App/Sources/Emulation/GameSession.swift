import Foundation
import Observation
import os

/// One running game: the core, its emulation thread, audio, and battery-save upkeep.
///
/// M2 skeleton: boots from the `.sav`, writes it when dirty (checked once a second), on pause
/// and on stop. auto.state, slots and the full UI-SPEC §6 rules arrive with M3.
@Observable
final class GameSession {
    let game: Game
    let info: CoreInfo
    private(set) var scale = 0
    var mode: ScaleMode = .integer
    private(set) var error: CoreError?

    let loop: EmulationLoop
    private let audio: AudioOutput
    private let store: GameStore
    @ObservationIgnored private var saveTimer: Timer?
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")

    init(game: Game, store: GameStore) throws {
        self.game = game
        self.store = store
        let rom = try Data(contentsOf: game.url)
        let core = try game.fruit.makeCore(rom: rom)
        if core.sramSize > 0, let sav = store.loadSave(for: game) {
            do {
                try core.writeSRAM(sav)
            } catch {
                // Wrong size or a foreign file: boot without it rather than refuse the game.
                Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")
                    .error("ignoring \(game.saveURL.lastPathComponent): \(String(describing: error))")
            }
        }
        info = core.info
        let audio = AudioOutput()
        self.audio = audio
        loop = EmulationLoop(core: core, audio: audio.ring)
        loop.onError = { [weak self] error in
            DispatchQueue.main.async { self?.error = error }
        }
        // didSet doesn't run during init, so hand the default to the loop directly.
        turbo = game.fruit == .crabapple ? [.a] : []
        loop.setTurbo(turbo)
    }

    deinit {
        saveTimer?.invalidate()
    }

    func start() {
        audio.start()
        loop.start()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.flushSave(onlyIfDirty: true)
        }
    }

    var paused: Bool {
        get { loop.paused }
        set {
            loop.paused = newValue
            if newValue {
                audio.pause()
                flushSave(onlyIfDirty: true)
            } else {
                audio.resume()
            }
        }
    }

    var fastForward: Bool {
        get { loop.fastForward }
        set { loop.fastForward = newValue }
    }

    func setInput(_ mask: InputMask, port: Int = 0) {
        loop.setInput(mask, port: port)
    }

    /// NES Turbo toggles (UI-SPEC 4.1). A is on by default, as in the mockup.
    var turbo: InputMask = [] {
        didSet { loop.setTurbo(turbo) }
    }

    func reportScale(_ scale: Int) {
        self.scale = scale
    }

    /// Writes the `.sav` unconditionally, then stops the loop and audio. The core is released
    /// when the session is.
    func stop() {
        saveTimer?.invalidate()
        saveTimer = nil
        flushSave(onlyIfDirty: false)
        loop.stop()
        audio.stop()
    }

    /// Reads SRAM on the loop thread and writes the `.sav` from there (exact bytes, atomic).
    private func flushSave(onlyIfDirty: Bool) {
        let game = game
        let store = store
        let log = log
        loop.perform { core in
            guard core.sramSize > 0, !onlyIfDirty || core.sramDirty else { return }
            do {
                try store.writeSave(core.readSRAM(), for: game)
            } catch {
                log.error("writing \(game.saveURL.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }
}
