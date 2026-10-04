import SwiftUI

/// Play (UI-SPEC 4.1/4.2): the picture at integer scale, the touch overlay, and in portrait the
/// top bar. Works in full-screen coordinates (the overlay ignores the safe area) and positions
/// everything from the safe-area insets itself.
struct PlayScreen: View {
    let session: GameSession
    let quit: () -> Void

    @State private var held: InputMask = []
    @State private var rewinding = false
    @State private var showingPause = false
    /// Hidden when a controller is in use (UI-SPEC 4.6; wired up with GameController later).
    @State private var controlsHidden = false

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
            let layout = OverlayLayout.make(fruit: session.game.fruit, size: full, safe: safe)
            let region = gameRegion(full: full, safe: safe, landscape: landscape, layout: layout)

            ZStack(alignment: .topLeading) {
                Self.ground

                GameMetalView(frames: session.loop.frames, mode: session.mode) { session.reportScale($0) }
                    .frame(width: region.width, height: region.height)
                    .position(x: region.midX, y: region.midY)
                    .accessibilityLabel("\(session.game.title), game screen")
                    .onTapGesture { if controlsHidden { controlsHidden = false } }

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
                        opacity: landscape ? 0.75 : 1,
                        onInput: { mask in
                            held = mask
                            session.setInput(mask)
                        },
                        onAction: handle
                    )
                    .frame(width: full.width, height: full.height)
                }
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .fbSheet(isPresented: $showingPause, heights: [220], showsClose: false, onShelf: true) {
            // Placeholder until the Pause screen (UI-SPEC 4.3/4.4) lands in the next chunk.
            VStack(spacing: Spacing.s12) {
                Button("Resume") { showingPause = false }.buttonStyle(.primary)
                Button("Quit to library", action: quit).buttonStyle(.quietLink)
            }
            .padding(.horizontal, Spacing.s16)
        }
        .onChange(of: showingPause) { _, shown in
            session.paused = shown
            if shown { release() }
        }
        .alert("The core stopped", isPresented: .constant(session.error != nil)) {
            Button("Quit", action: quit)
        } message: {
            Text(session.error.map { "\($0)" } ?? "")
        }
    }

    /// Portrait: below the top bar and above the controls. Landscape: the safe area inside the
    /// symmetric inset. Without touch controls, the controls' space goes to the picture.
    private func gameRegion(full: CGSize, safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat),
                            landscape: Bool, layout: OverlayLayout) -> CGRect {
        if landscape {
            let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 0)
            return CGRect(x: i, y: safe.top, width: full.width - 2 * i, height: full.height - safe.top - safe.bottom)
        }
        let top = safe.top + Self.topBarHeight
        let bottom = full.height - safe.bottom - (controlsHidden ? 0 : layout.reservedBottom)
        return CGRect(x: safe.leading, y: top, width: full.width - safe.leading - safe.trailing, height: max(0, bottom - top))
    }

    private var topBar: some View {
        HStack(spacing: Spacing.s12) {
            Button("Pause") { showingPause = true }
                .buttonStyle(.secondary)
                .foregroundStyle(Ink.shelfInk)
            Spacer(minLength: 0)
            Text("\(session.game.title) · \(session.info.fps, specifier: "%.1f") fps")
                .typeStyle(TypeScale.dataS)
                .foregroundStyle(Ink.shelfMuted)
                .lineLimit(1)
            Spacer(minLength: 0)
            switch session.game.fruit {
            case .strawberry:
                Toggle("FF", isOn: Binding(get: { session.fastForward }, set: { session.fastForward = $0 }))
                    .toggleStyle(.button)
                    .typeStyle(TypeScale.buttonS)
                    .tint(Ink.shelfInk)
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
            rewinding = began // the rewind ring arrives in a later chunk
        case .turbo(let bit):
            if began { session.turbo.formSymmetricDifference(bit) }
        case .dpad, .button:
            break
        }
    }

    /// Lets go of every button (on pause, so nothing stays held across it).
    private func release() {
        held = []
        session.setInput([])
    }
}
