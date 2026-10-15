import SwiftUI
import UIKit

/// Play (UI-SPEC 4.1/4.2): the picture at integer scale, the touch overlay, and in portrait the
/// top bar. Works in full-screen coordinates (the overlay ignores the safe area) and positions
/// everything from the safe-area insets itself.
struct PlayScreen: View {
    let session: GameSession
    let quit: () -> Void

    /// Touch-overlay buttons down.
    @State private var held: InputMask = []
    /// Kumquat's nub and Starfruit's stick: the touch stick's left X and Y, for drawing its knob.
    @State private var nub: (x: Int16, y: Int16) = (0, 0)
    /// Game-controller buttons down; the core gets touch ∪ controller.
    @State private var padMask: InputMask = []
    @State private var controller = ControllerInput()
    @AppStorage("hideControlsWithController") private var hideControlsWithController = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var rewinding = false
    @State private var showingPause = false
    /// Hidden when a controller is in use (UI-SPEC 4.6; wired up with GameController later).
    @State private var controlsHidden = false
    /// Mirrors the geometry, for choosing the Pause presentation outside the GeometryReader.
    @State private var isLandscape = false
    @AppStorage("controlOpacity") private var controlOpacity = 1.0
    @AppStorage("controlHaptics") private var controlHaptics = true

    private static let topBarHeight: CGFloat = Control.c44
    private static let ground = Color(Palette.bg.night.uiColor)

    var body: some View {
        GeometryReader { proxy in
            let safe = (
                top: proxy.safeAreaInsets.top,
                leading: proxy.safeAreaInsets.leading,
                bottom: proxy.safeAreaInsets.bottom,
                trailing: proxy.safeAreaInsets.trailing
            )
            let full = CGSize(
                width: proxy.size.width + safe.leading + safe.trailing,
                height: proxy.size.height + safe.top + safe.bottom
            )
            let landscape = full.width > full.height
            let layout = OverlayLayout.make(fruit: session.game.fruit, size: full, safe: safe, sixButton: session.sixButton,
                                            gameGear: session.isGameGear, neoAES: session.isNeoAES)
            let region = gameRegion(full: full, safe: safe, landscape: landscape, layout: layout)

            ZStack(alignment: .topLeading) {
                Self.ground

                GameMetalView(
                    frames: session.loop.frames,
                    display: session.display,
                    mode: session.mode,
                    par: session.aspect.par(for: session.display),
                    screens: session.screens,
                    // Portrait stacks the DS screens; landscape uses the Pause › Screens choice.
                    arrangement: landscape ? session.landscapeScreens : .stacked,
                    screenMap: session.screenMap
                ) { session.reportScale($0) }
                    .frame(width: region.width, height: region.height)
                    .position(x: region.midX, y: region.midY)
                    .accessibilityLabel("\(session.game.title), game screen")
                    .accessibilityIdentifier("play.screen")
                    .onTapGesture { if controlsHidden { controlsHidden = false } }

                // Pear: the stylus, over the picture and under the touch controls.
                if session.hasTouchScreen {
                    TouchScreenView(map: session.screenMap) { session.setTouch($0) }
                        .frame(width: region.width, height: region.height)
                        .position(x: region.midX, y: region.midY)
                }

                if !landscape {
                    topBar
                        .frame(width: full.width - safe.leading - safe.trailing - 2 * Spacing.s16, height: Self.topBarHeight)
                        .position(x: full.width / 2, y: safe.top + Self.topBarHeight / 2)
                }

                if !controlsHidden {
                    TouchOverlay(
                        layout: layout,
                        pressed: held,
                        turbo: session.turbo,
                        fastForward: session.fastForward,
                        rewinding: rewinding,
                        analogLit: session.analogLit,
                        stick: nub,
                        // Only Fill lets the picture run under the controls (UI-SPEC 4.2).
                        opacity: controlOpacity * (landscape && session.mode == .fill ? 0.75 : 1),
                        haptics: controlHaptics,
                        onInput: { mask in
                            held = mask
                            session.setInput(held.union(padMask))
                        },
                        onAction: handle,
                        onStick: { x, y in
                            // Kumquat's nub and Starfruit's stick (UI-SPEC §20, §21): LX/LY through set_axes.
                            nub = (x, y)
                            session.setAxes([x, y, 0, 0])
                        }
                    )
                    .frame(width: full.width, height: full.height)
                } else {
                    // UI-SPEC 4.6 footer: Menu pauses; a tap brings the touch controls back.
                    Text("☰ Pause · tap the screen to show touch controls")
                        .typeStyle(TypeScale.dataS)
                        .foregroundStyle(Ink.shelfMuted)
                        .position(x: full.width / 2, y: full.height - max(safe.bottom, Spacing.s8) - Spacing.s14)
                }

                toasts(over: region)

                // Landscape Pause: a right-side panel over a scrim (UI-SPEC 4.4).
                if landscape, showingPause {
                    Self.ground.opacity(0.5)
                        .onTapGesture { showingPause = false }
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        PauseView(session: session, landscape: true, resume: { showingPause = false }, quit: quit)
                            .environment(\.symmetricInset, SymmetricInsets.horizontal(
                                leading: safe.leading, trailing: safe.trailing, minimum: Spacing.s20))
                    }
                    .frame(width: full.width, height: full.height)
                    .transition(.move(edge: .trailing))
                }
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
            .onChange(of: landscape, initial: true) { _, now in isLandscape = now }
            .animation(.easeOut(duration: 0.2), value: showingPause)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // Portrait Pause: the bottom sheet (UI-SPEC 4.3).
        .fbSheet(
            isPresented: Binding(get: { showingPause && !isLandscape }, set: { if !$0 { showingPause = false } }),
            // Olive-Pause (palette row) and Mulberry-Pause (Aspect and Cartridge rows) are
            // taller, 600 pt; they scroll if text is large.
            // Pear-Pause adds the Screens row, a multi-disc PS1 game a third row of actions, and
            // Coconut the Console row.
            heights: [session.paletteApplies || session.aspectApplies || session.game.fruit == .mulberry || session.game.fruit == .pear
                      || session.isMultiDisc || session.game.fruit == .coconut ? 600 : 520],
            showsClose: false,
            onShelf: true
        ) {
            PauseView(session: session, landscape: false, resume: { showingPause = false }, quit: quit)
        }
        .onChange(of: showingPause) { _, shown in
            session.paused = shown
            if shown { release() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .inactive:
                // Control Centre, a call, the app switcher: stop and show Pause.
                showingPause = true
            case .background:
                // UI-SPEC 6: .sav + auto.state on backgrounding, inside a background task.
                let task = UIApplication.shared.beginBackgroundTask(withName: "FruitBasket.suspend")
                session.suspend()
                UIApplication.shared.endBackgroundTask(task)
            default:
                break
            }
        }
        .onAppear(perform: startController)
        .onDisappear { controller.stop() }
        .onChange(of: controller.connectedName) { _, name in
            if let name, hideControlsWithController {
                controlsHidden = true
                session.notice = "\(name) connected · touch controls hidden"
            } else if name == nil {
                controlsHidden = false
                padMask = []
                session.setInput(held)
            }
        }
        .onChange(of: controller.activity) { _, _ in
            // After a tap brought the overlay back, the next controller input hides it again.
            if controller.connectedName != nil, hideControlsWithController, !controlsHidden {
                controlsHidden = true
            }
        }
        .alert("The core stopped", isPresented: .constant(session.error != nil)) {
            Button("Quit", action: quit)
        } message: {
            Text(verbatim: session.error.map { String(describing: $0) } ?? "")
        }
    }

    /// The Saved toast (with Undo) and notices, laid over the bottom of the game region
    /// (UI-SPEC 4.5). Each clears itself after 4 s; the Saved one keeps the slot's old files until
    /// then, so Undo works.
    @ViewBuilder
    private func toasts(over region: CGRect) -> some View {
        let width = min(region.width - 2 * Spacing.s16, 380)
        if let saved = session.savedToast {
            Toast(
                title: "State \(saved.slot) saved",
                detail: saved.replaced.map { "\(PauseView.slotTime(saved.savedAt)) · replaced \(PauseView.slotTime($0))" }
                    ?? "\(PauseView.slotTime(saved.savedAt)) · new",
                thumbnail: saved.thumbnail,
                thumbnailAspect: session.game.slotAspect,
                actionTitle: "Undo",
                action: { session.undoLastSave() }
            )
            .frame(width: width)
            .accessibilityIdentifier("toast.saved")
            .position(x: region.midX, y: region.maxY - 44)
            .transition(.opacity)
            .task(id: saved.id) {
                try? await Task.sleep(for: .seconds(4))
                if session.savedToast?.id == saved.id { session.savedToast = nil }
            }
        } else if let notice = session.notice {
            Toast(title: notice)
                .frame(width: width)
                .accessibilityIdentifier("toast.notice")
                .position(x: region.midX, y: region.maxY - 36)
                .task(id: notice) {
                    try? await Task.sleep(for: .seconds(3))
                    if session.notice == notice { session.notice = nil }
                }
        }
    }

    /// Portrait: below the top bar and above the controls. Landscape: the safe area inside the
    /// symmetric inset. Without touch controls, the controls' space goes to the picture.
    private func gameRegion(full: CGSize, safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat),
                            landscape: Bool, layout: OverlayLayout) -> CGRect {
        if landscape {
            let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 0)
            let safeRect = CGRect(x: i, y: safe.top, width: full.width - 2 * i, height: full.height - safe.top - safe.bottom)
            // Integer mode never lets the controls cover the picture; Fill may (UI-SPEC 4.2).
            guard !controlsHidden, session.mode == .integer else { return safeRect }
            return layout.clearRegion(in: safeRect, screenWidth: full.width)
        }
        let top = safe.top + Self.topBarHeight
        let bottom = full.height - safe.bottom - (controlsHidden ? 0 : layout.reservedBottom)
        return CGRect(x: safe.leading, y: top, width: full.width - safe.leading - safe.trailing, height: max(0, bottom - top))
    }

    private var topBar: some View {
        HStack(spacing: Spacing.s12) {
            Button("Pause") { showingPause = true }
                .buttonStyle(SecondaryButtonStyle(onShelf: true))
                .accessibilityIdentifier("play.pause")
            Spacer(minLength: 0)
            Text("\(session.game.title) · \(session.info.fps, specifier: "%.1f") fps")
                .typeStyle(TypeScale.dataS)
                .foregroundStyle(Ink.shelfMuted)
                .lineLimit(1)
            Spacer(minLength: 0)
            switch session.game.fruit {
            case .strawberry, .olive, .mulberry, .fig, .coconut, .kiwi, .cherry, .durian, .plum, .kumquat, .starfruit:
                Toggle("FF", isOn: Binding(get: { session.fastForward }, set: { session.fastForward = $0 }))
                    .toggleStyle(.button)
                    .typeStyle(TypeScale.buttonS)
                    .tint(Ink.shelfInk)
                    .accessibilityIdentifier("play.fastForward")
            case .crabapple:
                Text("Rewind")
                    .typeStyle(TypeScale.buttonS)
                    .foregroundStyle(rewinding ? Self.ground : Ink.shelfInk)
                    .padding(.horizontal, Spacing.s12)
                    .frame(height: Control.c40)
                    .background(rewinding ? Ink.shelfInk : Color.clear)
                    .overlay(Rectangle().strokeBorder(Ink.shelfInk, lineWidth: Border.control))
                    .minimumHitTarget()
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in if !rewinding { handle(.rewind, began: true) } }
                        .onEnded { _ in handle(.rewind, began: false) })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("play.rewind")
            case .pear:
                // No fast-forward or rewind for DS; keep the title centred.
                Color.clear.frame(width: Control.c44, height: Control.c40)
            }
        }
    }

    private func handle(_ control: OverlayControl, began: Bool) {
        switch control {
        case .pause:
            if began { showingPause = true }
        case .fastForward:
            if began { session.fastForward.toggle() }
        case .rewind:
            rewinding = began
            session.rewinding = began && session.rewindEnabled
        case .turbo(let bit):
            if began { session.turbo.formSymmetricDifference(bit) }
        case .dpad, .button, .stick:
            break
        }
    }

    /// Lets go of every button (on pause, so nothing stays held across it).
    private func release() {
        held = []
        padMask = []
        session.setInput([])
        if session.hasTouchScreen { session.setTouch(nil) }
        if session.game.fruit == .kumquat || session.game.fruit == .starfruit {
            nub = (0, 0)
            session.setAxes([0, 0, 0, 0])
        }
    }

    private func startController() {
        guard !LaunchArguments.ignoreControllers else { return }
        controller.onMask = { mask in
            padMask = mask
            if !showingPause { session.setInput(held.union(mask)) }
        }
        controller.onMenu = { showingPause.toggle() }
        if session.game.fruit == .fig {
            controller.ps1 = true
            controller.onAxes = { session.setAxes($0) }
        } else if session.game.fruit == .kumquat {
            // The left stick is the nub; the triggers are L/R (UI-SPEC §20).
            controller.psp = true
            controller.onAxes = { session.setAxes($0) }
        } else if session.game.fruit == .starfruit {
            // The left stick is the stick, the right stick the C buttons, the triggers Z
            // (UI-SPEC §21).
            controller.n64 = true
            controller.onAxes = { session.setAxes($0) }
        } else if session.game.fruit == .coconut {
            // The left stick is the joystick and, in paddle mode, the knob (UI-SPEC §15).
            controller.reportsAxes = true
            controller.onAxes = { session.setAxes($0) }
        }
        controller.start()
    }
}
