import Foundation
import Observation
import UIKit
import os

/// The Saved toast (UI-SPEC 4.5).
struct SavedToastInfo: Equatable, Identifiable {
    let id = UUID()
    let slot: Int
    let thumbnail: UIImage?
    let savedAt: Date
    /// When the slot's previous contents were saved; nil if the slot was empty.
    let replaced: Date?
}

/// One running game: the core, its emulation thread, audio, battery saves and save states.
@Observable
final class GameSession {
    let game: Game
    let info: CoreInfo
    private(set) var scale = 0
    var mode: ScaleMode = .integer
    private(set) var error: CoreError?

    /// Slots 1...4 (index 0...3); nil = empty.
    private(set) var slots: [SlotInfo?] = Array(repeating: nil, count: StateStore.slotCount)
    /// The Save/Load target in Pause, 1...4.
    var selectedSlot = 1
    /// Shown over the game after Save state; its slot's old files are kept until it goes away.
    var savedToast: SavedToastInfo? {
        didSet {
            if let old = oldValue, old.id != savedToast?.id, old.id != undoneToast {
                states.commit(slot: old.slot)
            }
        }
    }
    /// A one-line notice over the game ("State 2 couldn't be loaded").
    var notice: String?
    /// The cartridge has battery-backed save memory (a `.sav` / `.srm` is kept). A DS cartridge
    /// only reports its save chip once the game first uses it (CORE-ABI v1.2 rule a), so this
    /// can turn true while playing; the save flushes update it.
    private(set) var hasBatterySave: Bool
    /// Olive: the cartridge runs in Game Boy Color mode.
    let isColor: Bool
    /// Olive: the DMG palette in use (only meaningful when `paletteApplies`).
    private(set) var palette: DMGPalette = .peaSoup
    /// The palette row shows for monochrome Game Boy games only; Color games keep their colours.
    var paletteApplies: Bool { game.fruit == .olive && !isColor }
    /// Mulberry: the cartridge's enhancement chip ("SuperFX", "SA-1", ...), "" for none.
    let cartChip: String
    /// The core's picture geometry (fixed for v1.0 cores).
    let display: CoreDisplay
    /// Pear: the two DS screens in the frame (CORE-ABI v1.2); empty for one-screen fruits.
    let screens: [CoreScreen]
    /// The renderer's latest screen layout, for mapping touches to the touch screen.
    @ObservationIgnored let screenMap = ScreenMap()
    /// Pear: how landscape shows the two screens (Pause › Screens). Portrait always stacks them.
    var landscapeScreens: ScreenArrangement = .topLarge {
        didSet { UserDefaults.standard.set(landscapeScreens.rawValue, forKey: ScreenArrangement.landscapeKey) }
    }
    /// The frame has a touch screen (Pear's bottom screen).
    var hasTouchScreen: Bool { screens.contains { $0.touch } }
    /// Pear: the lid is shut (Pause › Close lid). Games that support it sleep; opening wakes
    /// them. A player action only, never automatic; a new session starts with it open.
    var lidClosed = false {
        didSet {
            let closed = lidClosed
            loop.perform { core in (core as? PearCore)?.setLid(closed: closed) }
        }
    }
    /// Mulberry: 8:7 square pixels or 4:3 TV (Settings default, changeable in Pause).
    var aspect: PixelAspect = .square {
        didSet { UserDefaults.standard.set(aspect.rawValue, forKey: PixelAspect.defaultsKey) }
    }
    /// The Aspect control shows for cores whose pixels aren't square on a TV.
    var aspectApplies: Bool { display.tvParNum != display.tvParDen }
    /// Pause's `[CHIP] · battery save` line (Mulberry-Desk-Pause), "no battery save" when
    /// there's neither.
    var cartridgeLine: String { Self.cartridgeLine(chip: cartChip, batterySave: hasBatterySave) }

    static func cartridgeLine(chip: String, batterySave: Bool) -> String {
        let parts = [chip.isEmpty ? nil : chip, batterySave ? "battery save" : nil].compactMap { $0 }
        return parts.isEmpty ? "no battery save" : parts.joined(separator: " · ")
    }
    /// Continued from `auto.state` rather than cold-booted.
    let resumed: Bool
    /// NES: keep the rewind ring (Pause › Rewind), ~32 MB of snapshots every 2 frames.
    var rewindEnabled = true {
        didSet { applyRewindRecording() }
    }
    static let rewindBudgetBytes = 32 * 1024 * 1024

    /// Rewind held (UI-SPEC 4.1): play steps back through the ring.
    var rewinding: Bool {
        get { loop.rewinding }
        set {
            loop.rewinding = newValue
            if newValue {
                let seconds = Int(loop.rewindSecondsKept.rounded())
                notice = seconds > 0 ? "rewind · last \(seconds) seconds kept" : "rewind · nothing kept yet"
            }
        }
    }

    private func applyRewindRecording() {
        let on = rewindEnabled && game.fruit == .crabapple
        loop.setRewindRecording(budgetBytes: on ? Self.rewindBudgetBytes : nil)
    }

    let loop: EmulationLoop
    let states: StateStore
    private let audio: AudioOutput
    private let store: GameStore
    /// Play time, last played and covers (nil in tests that don't care).
    private let index: LibraryIndex?
    let romSHA1: String
    @ObservationIgnored private var saveTimer: Timer?
    @ObservationIgnored private var undoneToast: UUID?
    @ObservationIgnored private var clock = PlayClock()
    @ObservationIgnored private var recordedSeconds: TimeInterval = 0
    private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")

    /// UserDefaults keys for Settings › Play defaults.
    enum DefaultsKey {
        static let scaleMode = "defaultScaleMode"
        static let turboA = "turboDefaultA"
        static let turboB = "turboDefaultB"
    }

    init(game: Game, store: GameStore, index: LibraryIndex? = nil) throws {
        self.game = game
        self.store = store
        self.index = index
        let rom = try Data(contentsOf: game.url)
        let sha1 = StateStore.sha1Hex(rom)
        romSHA1 = sha1
        let states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: sha1)
        self.states = states
        let (core, resumed) = try Self.boot(game: game, rom: rom, store: store, states: states)
        self.resumed = resumed
        info = core.info
        hasBatterySave = core.sramSize > 0
        isColor = (core as? OliveCore)?.isColor ?? false
        cartChip = (core as? MulberryCore)?.cartChip ?? ""
        display = core.display
        screens = core.screens
        let audio = AudioOutput()
        self.audio = audio
        loop = EmulationLoop(core: core, audio: audio.ring)
        loop.onError = { [weak self] error in
            DispatchQueue.main.async { self?.error = error }
        }
        // Settings › Play defaults. didSet doesn't run during init, so hand turbo to the loop.
        let defaults = UserDefaults.standard
        mode = ScaleMode(rawValue: defaults.string(forKey: LauncherPrefs.scaleModeKey(game)) ?? "")
            ?? ScaleMode(rawValue: defaults.string(forKey: DefaultsKey.scaleMode) ?? "")
            ?? .integer
        aspect = PixelAspect.current(defaults: defaults)
        landscapeScreens = ScreenArrangement.landscape(defaults: defaults)
        if game.fruit == .crabapple {
            var t: InputMask = []
            if defaults.object(forKey: DefaultsKey.turboA) as? Bool ?? true { t.insert(.a) } // A on, as in the mockup
            if defaults.bool(forKey: DefaultsKey.turboB) { t.insert(.b) }
            turbo = t
        } else {
            turbo = []
        }
        loop.setTurbo(turbo)
        slots = states.allInfo()
        applyRewindRecording()
    }

    deinit {
        saveTimer?.invalidate()
    }

    /// Cold boot from the ROM plus the `.sav`, then Continue from `auto.state` if there is one
    /// (UI-SPEC 6). An `auto.state` that won't load (FB_ERR_STATE after an app update changed a
    /// core's state format) is discarded and the game cold-boots from the `.sav`, silently.
    static func boot(game: Game, rom: Data, store: GameStore, states: StateStore) throws -> (any FruitCore, resumed: Bool) {
        let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")
        func coldBoot() throws -> any FruitCore {
            let core = try game.fruit.makeCore(rom: rom)
            // No `sramSize > 0` gate: a DS core reports 0 until its save chip is sized, and a
            // restored save is what sizes it (CORE-ABI v1.2 rules a and b). A core without
            // battery memory refuses the write, which is logged and ignored like any other.
            if let sav = store.loadSave(for: game) {
                do {
                    try core.writeSRAM(sav)
                } catch {
                    // Wrong size or a foreign file (e.g. a DeSmuME .dsv, which Pear refuses):
                    // boot without it rather than refuse the game.
                    log.error("ignoring \(game.saveURL.lastPathComponent): \(String(describing: error))")
                }
            }
            return core
        }

        let core = try coldBoot()
        guard let auto = states.readAuto() else { return (core, false) }
        do {
            try core.loadState(auto)
            return (core, true)
        } catch {
            log.notice("auto.state didn't load (\(String(describing: error))); cold boot from .sav")
            states.deleteAuto()
            // A failed load may have touched the core; start over from a fresh one.
            return (try coldBoot(), false)
        }
    }

    func start() {
        audio.start()
        loop.start()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.flushSave(onlyIfDirty: true)
        }
        index?.markStarted(game, sha1: romSHA1)
        clock.resume()
        scheduleCoverCapture()
        applyCheats()
        applyPalette()
    }

    /// Olive: picks a DMG palette for this game or for every Game Boy game, and repaints now.
    func setPalette(_ palette: DMGPalette, everyGame: Bool) {
        DMGPalette.choose(palette, for: game, everyGame: everyGame)
        applyPalette()
    }

    /// Hands the current palette choice to the core (loop thread). The core repaints the frame
    /// at once, so a paused screen shows the new shades straight away.
    private func applyPalette() {
        guard paletteApplies else { return }
        let palette = DMGPalette.current(for: game)
        self.palette = palette
        let loop = loop
        loop.perform { core in
            (core as? OliveCore)?.setPalette(palette)
            core.publishFrame(to: loop.frames)
        }
    }

    /// NES cheat codes from the Game sheet's Settings… (one per line; empty clears).
    func applyCheats() {
        guard game.fruit == .crabapple else { return }
        let lines = (UserDefaults.standard.string(forKey: LauncherPrefs.cheatsKey(game)) ?? "")
            .split(whereSeparator: \.isNewline).map(String.init)
        loop.perform { core in (core as? NESCore)?.setCheats(lines) }
    }

    var paused: Bool {
        get { loop.paused }
        set {
            loop.paused = newValue
            if newValue {
                audio.pause()
                flushSave(onlyIfDirty: true)
                clock.pause()
                flushPlayTime()
            } else {
                audio.resume()
                clock.resume()
            }
        }
    }

    /// Adds the play time since the last flush to the library index.
    private func flushPlayTime() {
        let elapsed = clock.elapsed()
        index?.addPlayTime(elapsed - recordedSeconds, to: game)
        recordedSeconds = elapsed
    }

    /// The first time a game is played, a title frame ~6 s in becomes its cover (UI-SPEC 3.1;
    /// like the desktop launcher's covers/). Skipped if it's paused at that moment.
    private func scheduleCoverCapture() {
        guard let index, !index.hasCover(sha1: romSHA1) else { return }
        let sha1 = romSHA1
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, !self.paused else { return }
            self.loop.perform { core in
                let (w, h) = core.frameSize
                // Hi-res / interlaced SNES frames are stored at their base shape, so a cover
                // isn't a squashed or cropped strip.
                let logical = core.display.logicalSize(frameWidth: w, frameHeight: h)
                let pixels = core.framebufferData()
                DispatchQueue.global(qos: .utility).async {
                    guard let png = Thumbnail.png(rgba: pixels, width: w, height: h, scaledTo: logical) else { return }
                    DispatchQueue.main.async { index.saveCover(png, sha1: sha1) }
                }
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

    /// The stylus on the touch screen, in its own pixels; nil lifts it. Call per change: the
    /// core holds the last position (CORE-ABI v1.2 `set_touch`).
    func setTouch(_ point: (x: Int, y: Int)?) {
        loop.perform { core in core.setTouch(point) }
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
        savedToast = nil // keeps the new state; drops the Undo copy
        clock.pause()
        suspend()
        loop.stop()
        audio.stop()
    }

    /// Quit and backgrounding (UI-SPEC 6): write the `.sav` unconditionally and `auto.state`
    /// together, synchronously on the loop thread (the display link may already be stopped).
    /// Writing the `.sav` even when it isn't dirty means a state that later fails to load never
    /// costs the battery save.
    func suspend() {
        let game = game
        let store = store
        let states = states
        let log = log
        let known = hasBatterySave
        let ok = loop.performSync { [weak self] core in
            if core.sramSize > 0 {
                if !known { DispatchQueue.main.async { self?.hasBatterySave = true } }
                do {
                    try store.writeSave(core.readSRAM(), for: game)
                } catch {
                    log.error("writing \(game.saveURL.lastPathComponent): \(error.localizedDescription)")
                }
            }
            do {
                try states.writeAuto(core.saveState())
            } catch {
                log.error("writing auto.state: \(String(describing: error))")
            }
        }
        if !ok { log.error("suspend: the loop thread didn't answer in time") }
        flushPlayTime()
    }

    // MARK: Save states

    /// Saves the current frame's state to `slot` and shows the Saved toast. The slot's previous
    /// files are kept until the toast goes away, so Undo can put them back.
    func saveState(slot: Int) {
        let states = states
        loop.perform { [weak self] core in
            do {
                let state = try core.saveState()
                let (w, h) = core.frameSize
                let pixels = core.framebufferData()
                DispatchQueue.global(qos: .userInitiated).async {
                    let image = Thumbnail.image(rgba: pixels, width: w, height: h)
                    do {
                        let replaced = try states.write(state: state, thumbnailPNG: image?.pngData(), slot: slot)
                        DispatchQueue.main.async {
                            guard let self else { return }
                            self.slots = states.allInfo()
                            self.savedToast = SavedToastInfo(slot: slot, thumbnail: image, savedAt: Date(), replaced: replaced?.savedAt)
                        }
                    } catch {
                        DispatchQueue.main.async { self?.notice = "State \(slot) couldn't be saved" }
                    }
                }
            } catch {
                DispatchQueue.main.async { self?.notice = "State \(slot) couldn't be saved" }
            }
        }
    }

    /// The Saved toast's Undo: restore what the slot held before.
    func undoLastSave() {
        guard let toast = savedToast else { return }
        states.undo(slot: toast.slot)
        undoneToast = toast.id
        savedToast = nil
        slots = states.allInfo()
    }

    /// Loads `slot`, then runs one frame so the picture (and a paused screen) shows the loaded
    /// state rather than the frame before it (CORE-ABI: the framebuffer updates on run_frame).
    func loadState(slot: Int) {
        guard let data = try? states.read(slot: slot) else {
            notice = "State \(slot) couldn't be read"
            return
        }
        let loop = loop
        loop.perform { [weak self] core in
            do {
                try core.loadState(data)
                loop.clearRewindOnLoopThread() // the ring's past belongs to the old timeline
                core.setInput(port: 0, mask: [])
                try core.runFrame()
                core.publishFrame(to: loop.frames)
            } catch {
                DispatchQueue.main.async { self?.notice = "State \(slot) couldn't be loaded" }
            }
        }
    }

    func deleteState(slot: Int) {
        if savedToast?.slot == slot { savedToast = nil }
        states.delete(slot: slot)
        slots = states.allInfo()
    }

    /// Reads SRAM on the loop thread and writes the `.sav` from there (exact bytes, atomic).
    private func flushSave(onlyIfDirty: Bool) {
        let game = game
        let store = store
        let log = log
        let known = hasBatterySave
        loop.perform { [weak self] core in
            guard core.sramSize > 0 else { return }
            // A DS save chip is sized when the game first uses it; the Pause line follows.
            if !known { DispatchQueue.main.async { self?.hasBatterySave = true } }
            guard !onlyIfDirty || core.sramDirty else { return }
            do {
                try store.writeSave(core.readSRAM(), for: game)
            } catch {
                log.error("writing \(game.saveURL.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }
}
