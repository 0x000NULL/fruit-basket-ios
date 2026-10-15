import SwiftUI

/// Game sheet (UI-SPEC 3.2): cover, eyebrow, title, Continue (or Play) → Play, Saves · N,
/// Settings…, Remove, and facts with a "Library ›" link to the fruit's library.
struct GameSheet: View {
    let game: Game
    let openLibrary: (Fruit) -> Void

    @Environment(LibraryIndex.self) private var index
    @Environment(GameStore.self) private var store
    @Environment(GameLauncher.self) private var launcher
    @Environment(\.dismiss) private var dismiss
    @State private var showingSaves = false
    @State private var showingSettings = false
    @State private var removing: Game?

    private var record: LibraryRecord { index.record(for: game) }

    /// Filled state slots, plus the .sav.
    private var savesCount: Int {
        var n = FileManager.default.fileExists(atPath: game.saveURL.path(percentEncoded: false)) ? 1 : 0
        if let states = statesStore { n += states.allInfo().compactMap { $0 }.count }
        return n
    }

    private var statesStore: StateStore? {
        // A PS1 disc game's slots belong to its current disc (UI-SPEC §14).
        FigLibrary.statesKey(for: game, record: record).map { StateStore(documents: store.documents, fruit: game.fruit, romSHA1: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s18) {
                HStack(alignment: .top, spacing: Spacing.s16) {
                    CoverView(game: game, image: index.cover(for: game), system: store.systemLabel(game))
                        .frame(width: 112, height: 150)
                    VStack(alignment: .leading, spacing: Spacing.s8) {
                        Text("\(store.systemLabel(game)) · \(game.fruit.name)")
                            .typeStyle(TypeScale.eyebrow)
                            .foregroundStyle(Ink.muted)
                        Text(game.title)
                            .typeStyle(TypeScale.titleXl)
                            .foregroundStyle(Ink.ink)
                            .lineLimit(4)
                            .minimumScaleFactor(0.6)
                    }
                }

                Button(record.lastPlayed == nil ? "Play" : "Continue") {
                    dismiss()
                    launcher.play(game)
                }
                .buttonStyle(.primary(height: 56))
                .accessibilityIdentifier("game.continue")

                HStack(spacing: Spacing.s10) {
                    Button("Saves · \(savesCount)") { showingSaves = true }
                        .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                        .disabled(statesStore == nil)
                        .accessibilityIdentifier("game.saves")
                    Button("Settings…") { showingSettings = true }
                        .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                        .accessibilityIdentifier("game.settings")
                }
                Button("Remove") { removing = game }
                    .buttonStyle(.quietLink)
                    .accessibilityIdentifier("game.remove")

                FactGrid {
                    FactRow("Last played", RelativeDay.string(record.lastPlayed))
                    FactRow("Play time", RelativeDay.playTime(record.playSeconds))
                    FactRow(label: "File") { Text(breakablePath(game.relativePath)).factData() }
                    FactRow("Controls", "Touch · or a controller when connected")
                    if game.fruit == .olive {
                        if store.isColor(game) {
                            FactRow("Colours", "Game Boy Color · its own colours")
                        } else {
                            FactRow(label: "Palette") {
                                HStack(spacing: Spacing.s8) {
                                    PaletteSwatch(palette: DMGPalette.current(for: game)).frame(width: 48, height: 14)
                                    Text(DMGPalette.current(for: game).title).factSentence()
                                }
                            }
                        }
                    }
                    if game.fruit == .durian {
                        // A clone whose parent set isn't in the Library can't boot (UI-SPEC §18).
                        if let parent = DurianLibrary.missingParent(of: game, store: store) {
                            FactRow("Needs", "\(parent).zip in Durian/games")
                        }
                        let machine = NeoSettings.load(for: game)
                        FactRow("Machine", "\(machine.system.title) · \(machine.region.title)\(machine.freePlay ? " · free play" : "")")
                    }
                    if game.fruit == .kumquat {
                        // UI-SPEC §20: listed, but a retail image that was never decrypted can't run.
                        if KumquatLibrary.probe(game)?.encrypted == true {
                            FactRow("Status", "Encrypted. Kumquat plays decrypted games only.")
                        }
                        FactRow("Saves", "On the memory stick, Kumquat/ms0, shared by every PSP game.")
                    }
                    if game.fruit == .starfruit {
                        // UI-SPEC §21: the pak in the controller, chosen in Settings….
                        FactRow("Pak", StarfruitLibrary.pak(for: game).title)
                    }
                    FactRow(label: "Fruit") {
                        Button {
                            openLibrary(game.fruit)
                        } label: {
                            Text("\(game.fruit.name) · Library ›")
                                .typeStyle(TypeScale.ui)
                                .underline()
                                .foregroundStyle(Ink.ink)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("game.openLibrary")
                    }
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.bottom, Spacing.s20)
        }
        .sheet(isPresented: $showingSaves) {
            if let states = statesStore {
                SavesSheet(game: game, states: states) { slot in
                    showingSaves = false
                    dismiss()
                    launcher.play(game, loadSlot: slot)
                }
                .presentationDetents([.medium, .large])
                .fruitBasketAppearance()
            }
        }
        .sheet(isPresented: $showingSettings) {
            GameSettingsSheet(game: game)
                .presentationDetents([.medium, .large])
                .fruitBasketAppearance()
        }
        .removeGameDialog($removing)
        .onChange(of: store.games) { _, games in
            if !games.contains(game) { dismiss() } // removed
        }
    }
}

/// Saves · N: the four state slots (load or delete) and the battery save.
private struct SavesSheet: View {
    let game: Game
    let states: StateStore
    let load: (Int) -> Void
    @State private var slots: [SlotInfo?] = []
    /// Measured, so the tiles take their column (PauseView.slotGrid says why).
    @State private var rowWidth: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s16) {
            Text("Saves").typeStyle(TypeScale.titleM).foregroundStyle(Ink.shelfInk)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s10), count: 2), spacing: Spacing.s14) {
                ForEach(1...StateStore.slotCount, id: \.self) { slot in
                    let info = slots.indices.contains(slot - 1) ? slots[slot - 1] : nil
                    StateSlotTile(number: slot, aspect: game.slotAspect, thumbnail: info?.thumbnail,
                                  savedAt: info.map { PauseView.slotTime($0.savedAt) },
                                  width: rowWidth > 0 ? ((rowWidth - Spacing.s10) / 2).rounded(.down) : nil)
                        .onTapGesture { if info != nil { load(slot) } }
                        .accessibilityIdentifier("saves.slot.\(slot)")
                        .contextMenu {
                            if info != nil {
                                Button("Load state \(slot)") { load(slot) }
                                Button("Delete state \(slot)", role: .destructive) {
                                    states.delete(slot: slot)
                                    slots = states.allInfo()
                                }
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
            FactRow("Battery save", FileManager.default.fileExists(atPath: game.saveURL.path(percentEncoded: false))
                ? "\(game.saveURL.lastPathComponent), beside the game" : "none yet", onShelf: true)
            Spacer()
        }
        .padding(Spacing.s20)
        .background(Ink.shelf.ignoresSafeArea())
        .onAppear { slots = states.allInfo() }
    }
}

/// Per-game settings: Integer/Fill override and, for NES, cheat codes; for Kiwi, the 6-button pad;
/// for Durian, the machine (UI-SPEC §18).
private struct GameSettingsSheet: View {
    let game: Game
    @State private var scale: String = ""
    @State private var cheats: String = ""
    @State private var sixButton = false
    @State private var neo = NeoSettings()
    @State private var pak = N64Pak.controllerPak

    var body: some View {
        Form {
            Section("Screen") {
                Picker("Scale", selection: $scale) {
                    Text("Use the default").tag("")
                    Text("Integer").tag(ScaleMode.integer.rawValue)
                    Text("Fill").tag(ScaleMode.fill.rawValue)
                }
            }
            if game.fruit == .durian {
                Section {
                    Picker("System", selection: $neo.system) {
                        ForEach(NeoSettings.System.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("gameSettings.neoSystem")
                    Picker("Region", selection: $neo.region) {
                        ForEach(NeoSettings.Region.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("gameSettings.neoRegion")
                    Toggle("Free play", isOn: $neo.freePlay)
                        .accessibilityIdentifier("gameSettings.neoFreePlay")
                } header: {
                    Text("Machine")
                } footer: {
                    Text("An MVS takes coins and shows the arcade attract mode; an AES is the home console. The region picks the game's language. Applied the next time the game starts.")
                }
            }
            if game.fruit == .kiwi {
                Section {
                    Toggle("6-button pad", isOn: $sixButton)
                        .accessibilityIdentifier("gameSettings.sixButton")
                } header: {
                    Text("Controller")
                } footer: {
                    Text("The Avenue Pad 6 adds III–VI. Only for games made for it: others can misread it. Applied the next time the game starts.")
                }
            }
            if game.fruit == .starfruit {
                Section {
                    Picker("Controller pak", selection: $pak) {
                        ForEach(N64Pak.allCases) { Text($0.title).tag($0) }
                    }
                    .accessibilityIdentifier("gameSettings.n64Pak")
                } header: {
                    Text("Controller")
                } footer: {
                    Text("A Controller Pak keeps saves some games write to it, in a .mpk beside the game. A Rumble Pak shakes the controller, or the phone when no controller is connected. Applied the next time the game starts.")
                }
            }
            if game.fruit == .crabapple {
                Section {
                    TextEditor(text: $cheats)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 120)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } header: {
                    Text("Cheats")
                } footer: {
                    Text("One Game Genie code (6 or 8 letters), AAAA:VV or AAAA?CC:VV per line. Applied the next time the game starts.")
                }
            }
        }
        .onAppear {
            scale = UserDefaults.standard.string(forKey: LauncherPrefs.scaleModeKey(game)) ?? ""
            cheats = UserDefaults.standard.string(forKey: LauncherPrefs.cheatsKey(game)) ?? ""
            sixButton = UserDefaults.standard.bool(forKey: LauncherPrefs.sixButtonKey(game))
            neo = NeoSettings.load(for: game)
            pak = StarfruitLibrary.pak(for: game)
        }
        .onChange(of: scale) { _, value in
            if value.isEmpty {
                UserDefaults.standard.removeObject(forKey: LauncherPrefs.scaleModeKey(game))
            } else {
                UserDefaults.standard.set(value, forKey: LauncherPrefs.scaleModeKey(game))
            }
        }
        .onChange(of: cheats) { _, value in
            UserDefaults.standard.set(value, forKey: LauncherPrefs.cheatsKey(game))
        }
        .onChange(of: sixButton) { _, value in
            UserDefaults.standard.set(value, forKey: LauncherPrefs.sixButtonKey(game))
        }
        .onChange(of: pak) { _, value in
            guard game.fruit == .starfruit else { return }
            StarfruitLibrary.setPak(value, for: game)
        }
        .onChange(of: neo) { _, value in
            guard game.fruit == .durian else { return }
            let defaults = UserDefaults.standard
            defaults.set(Int(value.system.rawValue), forKey: NeoSettings.systemKey(game))
            defaults.set(Int(value.region.rawValue), forKey: NeoSettings.regionKey(game))
            defaults.set(value.freePlay, forKey: NeoSettings.freePlayKey(game))
        }
    }
}
