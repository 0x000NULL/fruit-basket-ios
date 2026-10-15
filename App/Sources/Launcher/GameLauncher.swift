import Foundation
import Observation
import os

extension GameSession: Identifiable {
    var id: URL { game.url }
}

/// Starts and ends play from anywhere in the launcher (Library, Continue card, Game sheet, fruit
/// libraries). RootView presents `playing` full screen.
@Observable
final class GameLauncher {
    private(set) var playing: GameSession?
    /// "Can't open this game" message.
    var failure: String?

    @ObservationIgnored let store: GameStore
    @ObservationIgnored let index: LibraryIndex
    @ObservationIgnored private let log = Logger(subsystem: "net.ethanaldrich.fruitbasket", category: "launcher")

    init(store: GameStore, index: LibraryIndex) {
        self.store = store
        self.index = index
    }

    /// Continue/Play: resumes from auto.state when there is one (GameSession.boot), optionally
    /// then loading a state slot (Game sheet › Saves).
    func play(_ game: Game, loadSlot: Int? = nil) {
        // A Neo Geo clone without its parent set can't boot (UI-SPEC §18): say which zip.
        if game.fruit == .durian, let parent = DurianLibrary.missingParent(of: game, store: store) {
            failure = "\(game.title) needs \(parent).zip in Durian/games."
            return
        }
        // A retail PSP image that was never decrypted can't run (UI-SPEC §20).
        if game.fruit == .kumquat, KumquatLibrary.probe(game)?.encrypted == true {
            failure = "\(game.title) is encrypted. Kumquat plays decrypted games only."
            return
        }
        do {
            let session = try GameSession(game: game, store: store, index: index)
            session.start()
            if let loadSlot { session.loadState(slot: loadSlot) }
            playing = session
        } catch let error as CoreError {
            log.error("play \(game.relativePath, privacy: .public): \(String(describing: error), privacy: .public)")
            failure = error == .rom
                ? "\(game.title) isn't a \(game.fruit.system) game \(game.fruit.name) can run."
                : "\(game.fruit.name) stopped: \(error)."
        } catch {
            log.error("play \(game.relativePath, privacy: .public): \(String(describing: error), privacy: .public)")
            failure = error.localizedDescription
        }
    }

    func quit() {
        playing?.stop()
        playing = nil
        store.rescan()
    }

    /// Remove… (UI-SPEC 3.2): the ROM, and optionally its .sav and save states.
    func remove(_ game: Game, alsoSaves: Bool) {
        // A PS1 disc game keeps one state folder per disc it has played (UI-SPEC §14).
        var keys = [index.record(for: game).sha1].compactMap { $0 }
        if game.fruit == .fig, game.isFolder { keys += FigLibrary.allDiscIDs(game).map { FigLibrary.statesKey($0) } }
        // PSP states key on the game_id, known from the probe even before the first play. The
        // memory stick is never removed: its saves belong to the PSP (UI-SPEC §20).
        if game.fruit == .kumquat, let id = KumquatLibrary.probe(game)?.gameID, !keys.contains(id) { keys.append(id) }
        // N64 states key on the game_id (UI-SPEC §21).
        if game.fruit == .starfruit, let id = StarfruitLibrary.gameID(for: game), !keys.contains(id) { keys.append(id) }
        let states = keys.map { StateStore.folder(documents: store.documents, fruit: game.fruit, romSHA1: $0) }
        store.remove(game, alsoSaves: alsoSaves, statesFolders: states)
        if game.fruit == .kumquat { KumquatLibrary.forget(game) }
        if game.fruit == .starfruit { StarfruitLibrary.forget(game) }
        index.remove(game)
    }
}
