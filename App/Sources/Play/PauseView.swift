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
    }

    // MARK: Layouts

    /// Scrolls when large Dynamic Type sizes outgrow the 520 pt sheet.
    private var portraitBody: some View {
        ScrollView {
            portraitContent
        }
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
            screenControl(height: Control.c40)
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
                    screenControl(height: Control.c36)
                    footer
                }
            }
        }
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
        case .strawberry:
            Button("Fast forward 2×") { session.fastForward.toggle() }
                .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true, isOn: session.fastForward))
                .accessibilityIdentifier("pause.fastForward")
        case .crabapple:
            Button("Rewind") { session.rewindEnabled.toggle() }
                .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true, isOn: session.rewindEnabled))
                .accessibilityHint("Keeps the last seconds so holding Rewind steps back")
                .accessibilityIdentifier("pause.rewind")
        }

        Button("Controls…") { showingControls = true }
            .buttonStyle(SecondaryButtonStyle(height: height, fullWidth: true, onShelf: true))
            .accessibilityIdentifier("pause.controls")
    }

    private func slotGrid(columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s10), count: columns), spacing: Spacing.s10) {
            ForEach(1...StateStore.slotCount, id: \.self) { slot in
                let info = session.slots[slot - 1]
                StateSlotTile(
                    number: slot,
                    aspect: fruit.slotAspect,
                    thumbnail: info?.thumbnail,
                    savedAt: info.map { Self.slotTime($0.savedAt) },
                    selected: slot == session.selectedSlot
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

    private var footer: some View {
        HStack {
            Button("Quit to library", action: quit)
                .buttonStyle(LinkButtonStyle(onShelf: true))
                .accessibilityIdentifier("pause.quit")
            Spacer()
            Text(session.info.width > 0 && session.hasBatterySave ? ".sav written" : "no battery save")
                .typeStyle(TypeScale.dataS)
                .foregroundStyle(Ink.shelfMuted)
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
