import SwiftUI

/// Pause (UI-SPEC 4.3 portrait sheet, 4.4 landscape side panel), always on the dark shelf.
struct PauseView: View {
    let session: GameSession
    let landscape: Bool
    let resume: () -> Void
    let quit: () -> Void

    /// "Load state…" puts the slots into pick-to-load mode.
    @State private var picking = false
    @State private var showingControls = false
    /// Fig: Swap disc… lists the game's discs.
    @State private var showingDiscs = false
    /// Olive: whether a palette pick applies to every Game Boy game (default) or this one.
    @State private var paletteEveryGame = true
    /// The slot row's width, measured (slotGrid).
    @State private var slotRowWidth: CGFloat = 0
    @Environment(\.symmetricInset) private var symmetricInset

    private var fruit: Fruit { session.game.fruit }

    var body: some View {
        Group {
            if landscape { landscapeBody } else { portraitBody }
        }
        .sheet(isPresented: $showingControls) {
            ControlsSettingsView(session: session)
                .presentationDetents([.medium])
                .fruitBasketAppearance()
        }
        .confirmationDialog("Swap disc", isPresented: $showingDiscs, titleVisibility: .visible) {
            ForEach(Array((session.discs?.discs ?? []).enumerated()), id: \.offset) { index, disc in
                Button(index == session.currentDisc ? "\(disc.label) · inserted" : disc.label) {
                    session.swapDisc(to: index)
                    resume()
                }
                .disabled(index == session.currentDisc)
                .accessibilityIdentifier("pause.disc.\(index + 1)")
            }
        } message: {
            Text("The lid opens, the new disc goes in, and the game carries on.")
        }
    }

    // MARK: Layouts

    /// Scrolls when large Dynamic Type sizes outgrow the 520 pt sheet.
    private var portraitBody: some View {
        ScrollView {
            portraitContent
        }
        .accessibilityIdentifier("pause.scroll")
        .scrollBounceBehavior(.basedOnSize)
    }

    private var portraitContent: some View {
        VStack(alignment: .leading, spacing: Spacing.s14) {
            title
            Button("Resume", action: resume)
                .buttonStyle(PrimaryButtonStyle(height: Control.c52, onShelf: true))
                .accessibilityIdentifier("pause.resume")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.s10), GridItem(.flexible())], spacing: Spacing.s10) {
                actionButtons(height: 48)
            }
            slotGrid(columns: 4)
            if fruit == .cherry { stateSaveNote }
            if session.paletteApplies { paletteRow(swatchHeight: 22) }
            screenControl(height: Control.c40)
            if session.aspectApplies { aspectControl(height: Control.c40) }
            if session.screens.count > 1 { screensControl(height: Control.c40) }
            if fruit == .mulberry { cartridgeRow }
            if fruit == .coconut { consoleRow(height: Control.c40) }
            footer
        }
        .padding(.horizontal, Spacing.s16)
    }

    private var landscapeBody: some View {
        // Scrolls when large Dynamic Type sizes outgrow the landscape height.
        ScrollView {
            HStack(alignment: .top, spacing: Spacing.s18) {
                VStack(alignment: .leading, spacing: Spacing.s10) {
                    title
                    Button("Resume", action: resume)
                        .buttonStyle(PrimaryButtonStyle(height: 48, onShelf: true))
                        .accessibilityIdentifier("pause.resume")
                    actionButtons(height: Control.c44)
                }
                .frame(width: 176)
                VStack(alignment: .leading, spacing: Spacing.s12) {
                    slotGrid(columns: 2)
                    if fruit == .cherry { stateSaveNote }
                    if session.paletteApplies { paletteRow(swatchHeight: 16) }
                    screenControl(height: Control.c36)
                    if session.aspectApplies { aspectControl(height: Control.c36) }
                    if session.screens.count > 1 { screensControl(height: Control.c36) }
                    if fruit == .mulberry { cartridgeRow }
                    if fruit == .coconut { consoleRow(height: Control.c36) }
                    footer
                }
            }
        }
        .accessibilityIdentifier("pause.scroll") // the tour swipes here: app.swipeUp() lands on the game
        .scrollBounceBehavior(.basedOnSize)
        // UI-SPEC 4.4: padding 16 44 16 20, the trailing side clearing the cutout.
        .padding(.top, Spacing.s16)
        .padding(.bottom, Spacing.s16)
        .padding(.leading, Spacing.s20)
        .padding(.trailing, max(symmetricInset, Spacing.s20) + Spacing.s24)
        .frame(width: 460 + max(symmetricInset, Spacing.s20) + Spacing.s24 - 44, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Ink.shelf)
        .overlay(alignment: .leading) { Rectangle().fill(Ink.shelfInk).frame(width: Border.strong) }
    }

    // MARK: Pieces

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s8) {
            Text(fruit.name.uppercased())
                .typeStyle(TypeScale.pause)
                .foregroundStyle(Ink.shelfInk)
            Text("No.\(fruit.number)")
                .typeStyle(TypeScale.pause)
                .foregroundStyle(Ink.shelfSeed)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func actionButtons(height: CGFloat) -> some View {
        Button("Save state") {
            session.saveState(slot: session.selectedSlot)
            resume() // the Saved toast shows over the running game (UI-SPEC 4.5)
        }
        .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true))
        .accessibilityIdentifier("pause.save")

        Button(picking ? "Pick a state" : "Load state…") { picking.toggle() }
            .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true, isOn: picking))
            .disabled(session.slots.allSatisfy { $0 == nil })
            .accessibilityIdentifier("pause.load")

        switch fruit {
        case .strawberry, .olive, .mulberry, .fig, .coconut, .kiwi, .cherry, .durian, .plum, .kumquat, .starfruit:
            Button("Fast forward 2×") { session.fastForward.toggle() }
                .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true, isOn: session.fastForward))
                .accessibilityIdentifier("pause.fastForward")
        case .crabapple:
            Button("Rewind") { session.rewindEnabled.toggle() }
                .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true, isOn: session.rewindEnabled))
                .accessibilityHint("Keeps the last seconds so holding Rewind steps back")
                .accessibilityIdentifier("pause.rewind")
        case .pear:
            // The DS hinge, as a player action (CORE-ABI v1.2 set_lid). Games that support it
            // sleep while it's shut.
            Button(session.lidClosed ? "Open lid" : "Close lid") { session.lidClosed.toggle() }
                .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true, isOn: session.lidClosed))
                .accessibilityHint("Games that support it sleep while the lid is shut")
                .accessibilityIdentifier("pause.lid")
        }

        // PS1 multi-disc games only (UI-SPEC §14).
        if session.isMultiDisc {
            Button("Swap disc…") { showingDiscs = true }
                .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true))
                .accessibilityIdentifier("pause.swapDisc")
        }

        Button("Controls…") { showingControls = true }
            .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true))
            .accessibilityIdentifier("pause.controls")
    }

    /// Olive-Pause: "Palette · game boy games only", four swatch radios (Pea soup, Pocket,
    /// Backlight, Paper), and the scope (this game or every Game Boy game).
    private func paletteRow(swatchHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Palette").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.shelfMuted)
                Text("game boy games only").typeStyle(TypeScale.dataS).foregroundStyle(Ink.shelfMuted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s8), count: 4), spacing: Spacing.s8) {
                ForEach(DMGPalette.allCases) { palette in
                    let selected = session.palette == palette
                    Button {
                        session.setPalette(palette, everyGame: paletteEveryGame)
                    } label: {
                        VStack(spacing: Spacing.s6) {
                            PaletteSwatch(palette: palette).frame(height: swatchHeight)
                            Text(palette.title).typeStyle(TypeScale.buttonS).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(selected ? Ink.shelfInk : Ink.shelfMuted)
                        .padding(Spacing.s6)
                        .overlay(Rectangle().strokeBorder(selected ? Ink.shelfInk : Ink.shelfRule,
                                                          lineWidth: selected ? Border.strong : Border.hairline))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(palette.title)
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("pause.palette.\(palette.rawValue)")
                }
            }
            Toggle("Use for every Game Boy game", isOn: $paletteEveryGame)
                .typeStyle(TypeScale.ui)
                .foregroundStyle(Ink.shelfInk)
                .tint(Ink.shelfInk)
                .accessibilityIdentifier("pause.palette.everyGame")
        }
    }

    /// Rows of tiles at a width measured from the row. Left to size themselves, the tiles shrank
    /// to their content on iOS 26 (iPhone 17 simulator): "E…" boxes in the 0.8.0 and 0.9.0 tours,
    /// first under a LazyVGrid, then under plain stacks. The 64 pt floor keeps a tile readable
    /// (4 fit in an iPhone SE's 343 pt).
    private func slotGrid(columns: Int) -> some View {
        let tileWidth: CGFloat? = slotRowWidth > 0
            ? max(64, ((slotRowWidth - Spacing.s10 * CGFloat(columns - 1)) / CGFloat(columns)).rounded(.down))
            : nil
        return VStack(alignment: .leading, spacing: Spacing.s10) {
            ForEach(Array(stride(from: 1, through: StateStore.slotCount, by: columns)), id: \.self) { first in
                HStack(alignment: .top, spacing: Spacing.s10) {
                    ForEach(first..<min(first + columns, StateStore.slotCount + 1), id: \.self) { slot in
                        slotTile(slot, width: tileWidth)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { slotRowWidth = $0 }
    }

    private func slotTile(_ slot: Int, width: CGFloat?) -> some View {
        let info = session.slots[slot - 1]
        return StateSlotTile(
            number: slot,
            aspect: session.game.slotAspect,
            thumbnail: info?.thumbnail,
            savedAt: info.map { Self.slotTime($0.savedAt) },
            selected: slot == session.selectedSlot,
            width: width
        )
        .onTapGesture { tap(slot) }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(picking && info != nil ? "Loads this state" : "Makes this the slot Save and Load use")
        .accessibilityIdentifier("pause.slot.\(slot)")
        .contextMenu {
            if info != nil {
                Button("Delete state \(slot)", role: .destructive) { session.deleteState(slot: slot) }
            }
        }
    }

    private func screenControl(height: CGFloat) -> some View {
        SegmentedControl(
            options: [
                (value: ScaleMode.integer, title: session.scale > 0 ? "Integer · \(session.scale)×" : "Integer"),
                (value: ScaleMode.fill, title: "Fill"),
            ],
            selection: Binding(get: { session.mode }, set: { session.mode = $0 }),
            height: height,
            onShelf: true
        )
        .accessibilityIdentifier("pause.screen")
    }

    /// Mulberry-Pause: Aspect, 8:7 (square pixels) or 4:3 · TV. Changes the Settings default too.
    private func aspectControl(height: CGFloat) -> some View {
        SegmentedControl(
            options: PixelAspect.allCases.map { (value: $0, title: $0.title(for: fruit)) },
            selection: Binding(get: { session.aspect }, set: { session.aspect = $0 }),
            height: height,
            onShelf: true
        )
        .accessibilityIdentifier("pause.aspect")
    }

    /// Pear: how landscape shows the two DS screens, Top large or Side by side. Portrait always
    /// stacks them, so the row says it's for landscape.
    private func screensControl(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s6) {
            Text("Screens in landscape").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.shelfMuted)
            SegmentedControl(
                options: ScreenArrangement.landscapeChoices.map { (value: $0, title: $0.title) },
                selection: Binding(get: { session.landscapeScreens }, set: { session.landscapeScreens = $0 }),
                height: height,
                onShelf: true
            )
            .accessibilityIdentifier("pause.screens")
        }
    }

    /// Coconut (UI-SPEC §15): the 2600's difficulty and TV TYPE switches. Each button names
    /// the switch's position and flips it ("Left B" → "Left A"); lit means A, or B&W.
    private func consoleRow(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s6) {
            Text("Console").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.shelfMuted)
            HStack(spacing: Spacing.s10) {
                ForEach(ConsoleSwitches.Toggle.allCases, id: \.self) { toggle in
                    Button(session.consoleSwitches.label(toggle)) { session.flip(toggle) }
                        .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true,
                                                          isOn: session.consoleSwitches.isOn(toggle)))
                        .accessibilityIdentifier("pause.console.\(toggle)")
                }
            }
        }
    }

    /// Cherry (UI-SPEC §17): a state carries the cartridge's RAM, so loading one rolls the
    /// battery save back too (the app keeps a `.sav.bak` of the one it replaces).
    private var stateSaveNote: some View {
        Text("Loading a state also restores the game's save from that moment.")
            .typeStyle(TypeScale.dataS)
            .foregroundStyle(Ink.shelfMuted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("pause.stateSaveNote")
    }

    /// Mulberry-Desk-Pause: "Cartridge  [CHIP] · battery save".
    private var cartridgeRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Cartridge").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.shelfMuted)
            Spacer()
            Text(session.cartridgeLine).typeStyle(TypeScale.dataS).foregroundStyle(Ink.shelfInk)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pause.cartridge")
    }

    private var footer: some View {
        HStack {
            Button("Quit to library", action: quit)
                .buttonStyle(LinkButtonStyle(onShelf: true))
                .accessibilityIdentifier("pause.quit")
            Spacer()
            // Mulberry's Cartridge row already says "no battery save"; don't repeat it here.
            if session.hasBatterySave || fruit != .mulberry {
                Text(session.saveFooter)
                    .typeStyle(TypeScale.dataS)
                    .foregroundStyle(Ink.shelfMuted)
            }
        }
    }

    private func tap(_ slot: Int) {
        session.selectedSlot = slot
        if picking, session.slots[slot - 1] != nil {
            picking = false
            session.loadState(slot: slot)
            resume()
        }
    }

    static func slotTime(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.month(.abbreviated).day())
    }
}

/// Controls… (UI-SPEC 4.3): Turbo for NES, touch-control opacity and haptics.
struct ControlsSettingsView: View {
    let session: GameSession
    @AppStorage("controlOpacity") private var opacity = 1.0
    @AppStorage("controlHaptics") private var haptics = true

    var body: some View {
        Form {
            if session.game.fruit == .crabapple {
                Section("Turbo") {
                    Toggle("Turbo A", isOn: turboBinding(.a))
                    Toggle("Turbo B", isOn: turboBinding(.b))
                }
            }
            Section("Touch controls") {
                LabeledContent("Opacity") {
                    Slider(value: $opacity, in: 0.3...1)
                }
                Toggle("Haptics", isOn: $haptics)
            }
        }
    }

    private func turboBinding(_ bit: InputMask) -> Binding<Bool> {
        Binding(
            get: { session.turbo.contains(bit) },
            set: { on in if on { session.turbo.insert(bit) } else { session.turbo.remove(bit) } }
        )
    }
}
