import SwiftUI

/// Landscape edge insets applied to **both** sides (UI-SPEC 1.3).
///
/// The mockups placed landscape controls a fixed 12-20 pt from the edges, so with the phone
/// rotated one way they sat under the camera cutout. The phone can be rotated either way, so this
/// pads both sides by the larger of the two safe-area insets (and at least `minimum`). Controls
/// clear the cutout whichever side it is on, and the layout stays symmetric, which keeps the game
/// picture centred.
enum SymmetricInsets {
    static func horizontal(leading: CGFloat, trailing: CGFloat, minimum: CGFloat) -> CGFloat {
        max(leading, trailing, minimum)
    }
}

private struct SymmetricInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// The horizontal inset `symmetricSafeAreaPadding` applied, for children that need to place
    /// things relative to it (the landscape Pause panel's trailing padding, UI-SPEC 4.4).
    var symmetricInset: CGFloat {
        get { self[SymmetricInsetKey.self] }
        set { self[SymmetricInsetKey.self] = newValue }
    }
}

extension View {
    /// Pads leading and trailing by `max(safe.leading, safe.trailing, minimum)`. Use it on Play
    /// and Pause layouts in landscape instead of fixed edge offsets.
    func symmetricSafeAreaPadding(minimum: CGFloat = Spacing.s12) -> some View {
        modifier(SymmetricSafeAreaPadding(minimum: minimum))
    }
}

private struct SymmetricSafeAreaPadding: ViewModifier {
    let minimum: CGFloat

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let inset = SymmetricInsets.horizontal(
                leading: proxy.safeAreaInsets.leading,
                trailing: proxy.safeAreaInsets.trailing,
                minimum: minimum
            )
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, inset)
                .environment(\.symmetricInset, inset)
                // The padded view spans the full width; its padding replaces the safe area.
                .ignoresSafeArea(.container, edges: .horizontal)
        }
    }
}

#Preview("Landscape, both sides inset", traits: .landscapeLeft) {
    ZStack {
        Ink.bg.ignoresSafeArea()
        HStack {
            Rectangle().fill(Ink.seed).frame(width: 120, height: 120)
            Spacer()
            Rectangle().fill(Ink.ink).frame(width: 120, height: 120)
        }
        .symmetricSafeAreaPadding()
    }
}
