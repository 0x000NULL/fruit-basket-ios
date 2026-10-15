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
    /// Coconut: the console's difficulty and TV TYPE switches (Pause › Console; UI-SPEC §15).
    /// A new session starts at the core's defaults (both B, colour); reset and state loads keep
    /// them, as the core does.
    private(set) var consoleSwitches = ConsoleSwitches()

    /// Coconut: flips one console switch by pressing its bit once on the loop thread.
    func flip(_ toggle: ConsoleSwitches.Toggle) {
        guard game.fruit == .coconut else { return }
        consoleSwitches.flip(toggle)
        loop.perform { core in (core as? CoconutCore)?.flip(toggle) }
    }

    /// Durian: the game runs as an AES (Select, not Coin, on the overlay).
    var isNeoAES: Bool { game.fruit == .durian && NeoSettings.load(for: game).system == .aes }

    /// Cherry: the core made a Game Gear (its Start key, no second pad, square pixels).
    var isGameGear: Bool { (loop.core as? CherryCore)?.isGameGear ?? false }

    /// Kiwi: the Avenue Pad 6 is plugged in (Game sheet › Settings…), so the overlay shows III-VI.
    /// Plum: the cart's header lists a 6-button pad, so the overlay shows X, Y, Z and Mode.
    var sixButton: Bool { (loop.core as? KiwiCore)?.sixButton ?? (loop.core as? PlumCore)?.sixButton ?? false }

    /// Mulberry: 8:7 square pixels or 4:3 TV (Settings default, changeable in Pause).
    var aspect: PixelAspect = .square {
        didSet { UserDefaults.standard.set(aspect.rawValue, forKey: PixelAspect.defaultsKey(for: game.fruit)) }
    }
    /// The Aspect control shows for cores whose pixels aren't square on a TV, unless every frame
    /// fills 4:3 anyway (v1.3 `FB_DISPLAY_ASPECT_4_3`: Coconut's `tv_par` is 103/60).
    var aspectApplies: Bool { display.tvParNum != display.tvParDen && !display.aspect43 }
    /// Pause's `[CHIP] · battery save` line (Mulberry-Desk-Pause), "no battery save" when
    /// there's neither.
    var cartridgeLine: String { Self.cartridgeLine(chip: cartChip, batterySave: hasBatterySave) }

    /// Pause's footer: ".sav written", "no battery save", or Kumquat's "saves on the memory
    /// stick" (UI-SPEC §20).
    var saveFooter: String {
        if game.fruit == .kumquat { return "saves on the memory stick" }
        // Starfruit: whichever of its two saves was written last (UI-SPEC §21).
        if let lastWritten { return "\(lastWritten) written" }
        return info.width > 0 && hasBatterySave ? ".\(game.fruit.saveExtension) written" : "no battery save"
    }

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
    /// The current disc's states for a PS1 disc game (they change on a disc swap), else the
    /// ROM's.
    private(set) var states: StateStore
    private let audio: AudioOutput
    private let store: GameStore
    /// Play time, last played and covers (nil in tests that don't care).
    private let index: LibraryIndex?
    /// The game key: the ROM's SHA-1, or disc 1's disc_id for a PS1 disc game (covers, play
    /// time; UI-SPEC §14).
    let romSHA1: String
    /// Fig: the game's discs (nil for a ROM or a loose EXE) and the one inserted.
    let discs: DiscSet?
    private(set) var currentDisc = 0
    /// Fig: Pause offers Swap disc… (UI-SPEC §14).
    var isMultiDisc: Bool { (discs?.discs.count ?? 0) > 1 }
    /// Fig: the DualShock's analog LED, which lights the overlay's Analog key.
    private(set) var analogLit = false
    @ObservationIgnored private var analogTimer: Timer?
    /// Starfruit: ".sav" or ".mpk", the save written last, for Pause's footer.
    private(set) var lastWritten: String?
    /// Starfruit with a Rumble Pak: drives a motor from the frame on screen (UI-SPEC §21).
    @ObservationIgnored private var rumble: Rumble?
    @ObservationIgnored private var rumbleTimer: Timer?
    /// Kumquat: copies settled save folders to `ms0-backup`, on the loop thread (UI-SPEC §20).
    @ObservationIgnored private var stickBackup: StickBackup?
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
        let core: any FruitCore
        if game.fruit == .durian {
            let booted = try Self.bootDurian(game: game, store: store)
            core = booted.core
            resumed = booted.resumed
            states = booted.states
            romSHA1 = booted.gameKey
            discs = nil
        } else if game.fruit == .kumquat {
            let booted = try Self.bootKumquat(game: game, store: store)
            core = booted.core
            resumed = booted.resumed
            states = booted.states
            romSHA1 = booted.gameKey
            discs = nil
        } else if game.fruit == .starfruit {
            let booted = try Self.bootStarfruit(game: game, store: store)
            core = booted.core
            resumed = booted.resumed
            states = booted.states
            romSHA1 = booted.gameKey
            discs = nil
        } else if game.fruit == .fig, game.isFolder {
            let booted = try Self.bootDisc(game: game, store: store)
            core = booted.core
            resumed = booted.resumed
            states = booted.states
            romSHA1 = booted.gameKey
            discs = booted.discs
            currentDisc = booted.disc
        } else {
            let rom = try Data(contentsOf: game.url)
            let sha1 = StateStore.sha1Hex(rom)
            romSHA1 = sha1
            let states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: sha1)
            self.states = states
            let booted = try Self.boot(game: game, rom: rom, store: store, states: states)
            core = booted.0
            resumed = booted.resumed
            discs = nil
        }
        info = core.info
        hasBatterySave = core.batterySaveKnown
        isColor = (core as? OliveCore)?.isColor ?? false
        cartChip = (core as? MulberryCore)?.cartChip ?? ""
        display = core.display
        screens = core.screens
        let audio = AudioOutput()
        self.audio = audio
        loop = EmulationLoop(core: core, audio: audio.ring, queueDepth: FrameQueuePrefs.depth(for: game.fruit))
        loop.onError = { [weak self] error in
            DispatchQueue.main.async { self?.error = error }
        }
        // Settings › Play defaults. didSet doesn't run during init, so hand turbo to the loop.
        let defaults = UserDefaults.standard
        mode = ScaleMode(rawValue: defaults.string(forKey: LauncherPrefs.scaleModeKey(game)) ?? "")
            ?? ScaleMode(rawValue: defaults.string(forKey: DefaultsKey.scaleMode) ?? "")
            ?? .integer
        aspect = PixelAspect.current(defaults: defaults, fruit: game.fruit)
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
        if game.fruit == .kumquat {
            stickBackup = StickBackup(stick: KumquatLibrary.stick(documents: store.documents),
                                      backup: KumquatLibrary.stickBackup(documents: store.documents))
        }
    }

    deinit {
        saveTimer?.invalidate()
        analogTimer?.invalidate()
        rumbleTimer?.invalidate()
    }

    /// Cold boot from the ROM plus the `.sav`, then Continue from `auto.state` if there is one
    /// (UI-SPEC 6). An `auto.state` that won't load (FB_ERR_STATE after an app update changed a
    /// core's state format) is discarded and the game cold-boots from the `.sav`, silently.
    static func boot(game: Game, rom: Data, store: GameStore, states: StateStore) throws -> (any FruitCore, resumed: Bool) {
        try boot(game: game, store: store, states: states) { try game.fruit.makeCore(rom: rom, game: game) }
    }

    /// `boot` for any way of making the core (a ROM, or a PS1 disc's files).
    static func boot(game: Game, store: GameStore, states: StateStore,
                     make: () throws -> any FruitCore) throws -> (any FruitCore, resumed: Bool) {
        let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")
        func coldBoot() throws -> any FruitCore {
            let core = try make()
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

    /// A Neo Geo game (UI-SPEC §18): its files through `create_files` with the game's machine
    /// settings, the save `<game_id>.sav` and the states under the game_id. The first core tells
    /// the game_id, then boots.
    static func bootDurian(game: Game, store: GameStore) throws -> (core: any FruitCore, resumed: Bool, states: StateStore, gameKey: String) {
        let settings = NeoSettings.load(for: game)
        let urls = DurianLibrary.files(for: game, store: store)
        func make() throws -> DurianCore { try DurianCore(files: DurianFiles(urls), settings: settings) }
        var first: DurianCore? = try make()
        let id = first?.gameID ?? game.title
        // Before the boot restores the save: Game.saveURL follows it.
        DurianLibrary.setGameID(id, for: game)
        let key = DurianLibrary.statesKey(id)
        let states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: key)
        let (core, resumed) = try boot(game: game, store: store, states: states) {
            if let core = first {
                first = nil
                return core
            }
            return try make()
        }
        return (core, resumed, states, key)
    }

    /// A PSP game (UI-SPEC §20): a UMD image read through its file, or a .pbp/.elf from memory,
    /// with the shared memory stick set before the first frame. States key on the game_id.
    static func bootKumquat(game: Game, store: GameStore) throws -> (core: any FruitCore, resumed: Bool, states: StateStore, gameKey: String) {
        let stick = KumquatLibrary.stick(documents: store.documents)
        KumquatLibrary.makeStick(documents: store.documents)
        func make() throws -> KumquatCore {
            let core = KumquatLibrary.isImage(game.url)
                ? try KumquatCore(image: game.url)
                : try KumquatCore(rom: Data(contentsOf: game.url))
            try core.setMemstick(stick)
            return core
        }
        // The first core tells the game_id, then boots.
        var first: KumquatCore? = try make()
        let key = first?.gameID ?? game.title
        let states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: key)
        let (core, resumed) = try boot(game: game, store: store, states: states) {
            if let core = first {
                first = nil
                return core
            }
            return try make()
        }
        return (core, resumed, states, key)
    }

    /// An N64 game (UI-SPEC §21): the cartridge from memory with the game's pak, the Controller
    /// Pak's 32 KiB from `<game_id>.mpk` (restored whether or not it's plugged in), then the
    /// `.sav` and `auto.state` as for every cartridge. States key on the game_id.
    static func bootStarfruit(game: Game, store: GameStore) throws -> (core: any FruitCore, resumed: Bool, states: StateStore, gameKey: String) {
        let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")
        let rom = try Data(contentsOf: game.url)
        let pak = StarfruitLibrary.pak(for: game)
        let pakURL = StarfruitLibrary.pakURL(for: game)
        func make() throws -> StarfruitCore {
            let core = try StarfruitCore(rom: rom)
            core.setPak(pak)
            if let mpk = try? Data(contentsOf: pakURL) {
                do {
                    try core.writePak(mpk)
                } catch {
                    log.error("ignoring \(pakURL.lastPathComponent): \(String(describing: error))")
                }
            }
            return core
        }
        var first: StarfruitCore? = try make()
        let key = StarfruitLibrary.key(for: game)
        if let id = first?.gameID, id != key {
            log.error("game_id: the app read \(key), the core says \(id)")
        }
        let states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: key)
        let (core, resumed) = try boot(game: game, store: store, states: states) {
            if let core = first {
                first = nil
                return core
            }
            return try make()
        }
        return (core, resumed, states, key)
    }

    struct DiscBoot {
        let core: any FruitCore
        let resumed: Bool
        let states: StateStore
        let gameKey: String
        let discs: DiscSet
        let disc: Int
    }

    /// A PS1 disc game (UI-SPEC §14): boots the disc it was last left on, with memory card 1
    /// from `<Title>.mcd` and that disc's own `auto.state` (a state holds no disc, so it only
    /// loads with its own disc in). The game key is disc 1's disc_id.
    static func bootDisc(game: Game, store: GameStore) throws -> DiscBoot {
        let discs = try DiscSet.load(folder: game.url).get()
        var index = FigLibrary.currentDisc(game)
        if !discs.discs.indices.contains(index) { index = 0 }
        let disc = discs.discs[index]
        // The first core tells the disc's id, then boots it.
        var first: FigCore? = try FigCore(disc: DiscFiles(disc))
        let id = FigLibrary.discKey(first?.discID ?? "", game: game, disc: index)
        FigLibrary.setDiscID(id, for: game, disc: index)
        let gameKey: String
        if index == 0 {
            gameKey = id
        } else if let known = FigLibrary.discID(game, disc: 0) {
            gameKey = known
        } else {
            let raw = (try? DiscFiles(discs.discs[0])).flatMap { FigCore.discID(of: $0) } ?? ""
            gameKey = FigLibrary.discKey(raw, game: game, disc: 0)
            FigLibrary.setDiscID(gameKey, for: game, disc: 0)
        }
        let states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: FigLibrary.statesKey(id))
        let (core, resumed) = try boot(game: game, store: store, states: states) {
            if let core = first {
                first = nil
                return core
            }
            return try FigCore(disc: DiscFiles(disc))
        }
        return DiscBoot(core: core, resumed: resumed, states: states, gameKey: FigLibrary.statesKey(gameKey),
                        discs: discs, disc: index)
    }

    /// Fig: Swap disc… (UI-SPEC §14). The core opens the lid for 60 frames and closes it on the
    /// new disc; the states and slots switch to the new disc's.
    func swapDisc(to index: Int) {
        guard let discs, discs.discs.indices.contains(index), index != currentDisc else { return }
        let disc = discs.discs[index]
        let files: DiscFiles
        do {
            files = try DiscFiles(disc)
        } catch {
            notice = "\(disc.label) couldn't be opened"
            return
        }
        let game = game
        loop.perform { [weak self] core in
            guard let fig = core as? FigCore else { return }
            let raw = FigCore.discID(of: files) ?? ""
            do {
                try fig.setDisc(files)
            } catch {
                DispatchQueue.main.async { self?.notice = "\(disc.label) couldn't be inserted" }
                return
            }
            let id = FigLibrary.discKey(raw, game: game, disc: index)
            DispatchQueue.main.async { self?.didSwap(to: index, id: id) }
        }
    }

    private func didSwap(to index: Int, id: String) {
        savedToast = nil // commits a pending slot to the old disc's states
        FigLibrary.setCurrentDisc(index, for: game)
        FigLibrary.setDiscID(id, for: game, disc: index)
        states = StateStore(documents: store.documents, fruit: game.fruit, romSHA1: FigLibrary.statesKey(id))
        currentDisc = index
        slots = states.allInfo()
        notice = "\(discs?.discs[index].label ?? "Disc") inserted"
    }

    func start() {
        audio.start()
        loop.start()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.flushSave(onlyIfDirty: true)
        }
        index?.markStarted(game, sha1: romSHA1)
        clock.resume()
        if game.fruit == .fig {
            analogTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                self?.pollAnalog()
            }
        }
        if game.fruit == .starfruit, StarfruitLibrary.pak(for: game) == .rumblePak {
            let rumble = Rumble()
            self.rumble = rumble
            rumbleTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                guard let self else { return }
                rumble.update(!self.paused && self.loop.rumbling)
            }
        }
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
                rumble?.update(false)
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
                // isn't a squashed or cropped strip; a PS1 frame of any size is stored at 4:3.
                let picture = core.display.picture(frameWidth: w, frameHeight: h, par: 1)
                let logical = (width: Int((Double(picture.native.width) * picture.par).rounded()), height: picture.native.height)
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
        // Coconut's L, R and X flip console switches; only Pause does that (`flip`).
        let mask = game.fruit == .coconut ? mask.subtracting(ConsoleSwitches.bits) : mask
        loop.setInput(mask, port: port)
    }

    /// Fig and Coconut: a controller's sticks (left X, left Y, right X, right Y; Y positive
    /// down). The core holds them until the next call. Coconut reads the left X as the paddle.
    func setAxes(_ axes: [Int16], port: Int = 0) {
        loop.perform { core in
            (core as? FigCore)?.setAxes(port: port, axes)
            (core as? CoconutCore)?.setAxes(port: port, axes)
            (core as? KumquatCore)?.setAxes(port: port, axes)
            (core as? StarfruitCore)?.setAxes(port: port, axes)
        }
    }

    /// Reads the analog LED (the game may switch it itself) for the overlay's Analog key.
    private func pollAnalog() {
        loop.perform { [weak self] core in
            let lit = (core as? FigCore)?.padAnalog(port: 0) ?? false
            DispatchQueue.main.async {
                guard let self, self.analogLit != lit else { return }
                self.analogLit = lit
            }
        }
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
        analogTimer?.invalidate()
        analogTimer = nil
        rumbleTimer?.invalidate()
        rumbleTimer = nil
        rumble?.stop()
        savedToast = nil // keeps the new state; drops the Undo copy
        clock.pause()
        if let stickBackup {
            loop.perform { core in
                if let kumquat = core as? KumquatCore { stickBackup.settle(writes: kumquat.memstickWrites) }
            }
        }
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
            if core.batterySaveKnown {
                if !known { DispatchQueue.main.async { self?.hasBatterySave = true } }
                do {
                    if core.consumeSaveBackup() { store.backUpSave(for: game) }
                    try store.writeSave(core.readSRAM(), for: game)
                } catch {
                    log.error("writing \(game.saveURL.lastPathComponent): \(error.localizedDescription)")
                }
            }
            if let n64 = core as? StarfruitCore { Self.flushPak(n64, game: game, session: self) }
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
                loop.flushQueueOnLoopThread() // and so do the frames waiting to be shown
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
    /// Kumquat has no `.sav`: its memory-stick backup ticks instead (UI-SPEC §20).
    private func flushSave(onlyIfDirty: Bool) {
        let game = game
        let store = store
        let log = log
        let known = hasBatterySave
        if let stickBackup {
            loop.perform { core in
                guard let kumquat = core as? KumquatCore else { return }
                stickBackup.tick(writes: kumquat.memstickWrites)
            }
            return
        }
        loop.perform { [weak self] core in
            if let n64 = core as? StarfruitCore { Self.flushPak(n64, game: game, session: self) }
            // Read first: for Cherry, a dirty cart RAM is what makes the save worth keeping.
            let dirty = core.sramDirty
            guard core.batterySaveKnown else { return }
            // A DS save chip is sized when the game first uses it, and a Cherry cart's RAM is a
            // save once the game writes it; the Pause line follows.
            if !known { DispatchQueue.main.async { self?.hasBatterySave = true } }
            guard !onlyIfDirty || dirty else { return }
            do {
                if core.consumeSaveBackup() { store.backUpSave(for: game) }
                try store.writeSave(core.readSRAM(), for: game)
                if game.fruit == .starfruit { DispatchQueue.main.async { self?.lastWritten = ".sav" } }
            } catch {
                log.error("writing \(game.saveURL.lastPathComponent): \(error.localizedDescription)")
            }
        }
    }

    /// Starfruit: writes the Controller Pak's 32 KiB to `<game_id>.mpk` when the game changed
    /// them (loop thread). A game that never touches its pak leaves no `.mpk`.
    private static func flushPak(_ core: StarfruitCore, game: Game, session: GameSession?) {
        guard core.pakDirty else { return }
        let url = StarfruitLibrary.pakURL(for: game)
        do {
            try core.readPak().write(to: url, options: .atomic)
            DispatchQueue.main.async { [weak session] in session?.lastWritten = ".mpk" }
        } catch {
            Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "session")
                .error("writing \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }
}
