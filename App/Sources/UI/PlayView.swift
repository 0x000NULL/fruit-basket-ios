import SwiftUI

/// M2 Play screen: the Metal picture at integer scale plus a plain button strip so the
/// skeleton can be driven by hand. The UI-SPEC touch overlays and Pause come in M3.
struct PlayView: View {
    let session: GameSession
    let quit: () -> Void
    @State private var held: InputMask = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Quit", action: quit)
                Spacer()
                Text("\(session.game.title) · \(session.info.fps, specifier: "%.1f") fps · \(session.scale)×")
                    .font(.caption.monospaced())
                    .lineLimit(1)
                Spacer()
                if session.game.fruit == .strawberry {
                    Toggle("FF", isOn: Binding(get: { session.fastForward }, set: { session.fastForward = $0 }))
                        .toggleStyle(.button)
                }
            }
            .padding(.horizontal)
            .frame(height: 44)

            GameMetalView(frames: session.loop.frames, mode: session.mode) { session.reportScale($0) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            controls
                .padding()
        }
        .background(Color.black)
        .foregroundStyle(.white)
        .statusBarHidden()
        .alert("The core stopped", isPresented: .constant(session.error != nil)) {
            Button("Quit", action: quit)
        } message: {
            Text("\(session.error.map { "\($0)" } ?? "")")
        }
    }

    private var controls: some View {
        HStack(alignment: .center, spacing: 24) {
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                GridRow { Color.clear.frame(width: 44, height: 44); key("▲", .up); Color.clear.frame(width: 44, height: 44) }
                GridRow { key("◀", .left); Color.clear.frame(width: 44, height: 44); key("▶", .right) }
                GridRow { Color.clear.frame(width: 44, height: 44); key("▼", .down); Color.clear.frame(width: 44, height: 44) }
            }
            VStack(spacing: 8) {
                if session.game.fruit == .strawberry {
                    HStack { key("L", .l); key("R", .r) }
                }
                HStack { key("Sel", .select); key("Start", .start) }
            }
            HStack(spacing: 8) {
                key("B", .b)
                key("A", .a)
            }
        }
    }

    /// A press-and-hold key: down on touch, up on release, multi-touch across keys.
    private func key(_ label: String, _ bit: InputMask) -> some View {
        Text(label)
            .font(.system(size: 15, weight: .bold))
            .frame(width: 44, height: 44)
            .background(held.contains(bit) ? Color.white.opacity(0.35) : Color.white.opacity(0.12))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in press(bit, down: true) }
                    .onEnded { _ in press(bit, down: false) }
            )
    }

    private func press(_ bit: InputMask, down: Bool) {
        let before = held
        if down { held.insert(bit) } else { held.remove(bit) }
        if held != before { session.setInput(held) }
    }
}
