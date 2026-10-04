import SwiftUI

/// Primary action: ink fill, bg text, square, 52 pt (`Control.c52`), or 56 pt for the Game
/// sheet's Continue (UI-SPEC 3.2).
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = Control.c52
    var fullWidth = true
    /// On the always-dark shelf (Pause), whatever the theme.
    var onShelf = false

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, height: height, fullWidth: fullWidth, onShelf: onShelf)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    let fullWidth: Bool
    let onShelf: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .typeStyle(TypeScale.buttonXl)
            .foregroundStyle(onShelf ? Ink.shelf : Ink.bg)
            .padding(.horizontal, Spacing.s20)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background((onShelf ? Ink.shelfInk : Ink.ink).opacity(configuration.isPressed ? 0.8 : 1))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// Secondary: 1.5 pt ink border (`Border.control`), 40 pt (`Control.c40`), with the hit area
/// grown to the 44 pt touch target.
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = Control.c40
    var fullWidth = false
    var onShelf = false
    /// Shown filled, for toggles that are on (FF 2x, Rewind).
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        let ink = onShelf ? Ink.shelfInk : Ink.ink
        let ground = onShelf ? Ink.shelf : Ink.bg
        return configuration.label
            .typeStyle(TypeScale.buttonM)
            .foregroundStyle(isOn ? ground : ink)
            .padding(.horizontal, Spacing.s12)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .overlay(Rectangle().strokeBorder(ink, lineWidth: Border.control))
            .background(isOn ? ink : (configuration.isPressed ? ink.opacity(0.15) : Color.clear))
            .minimumHitTarget()
    }
}

/// Quiet text link in muted (Remove, Close, Quit to library).
struct LinkButtonStyle: ButtonStyle {
    var onShelf = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typeStyle(TypeScale.ui)
            .underline()
            .foregroundStyle(onShelf
                ? (configuration.isPressed ? Ink.shelfInk : Ink.shelfMuted)
                : (configuration.isPressed ? Ink.ink : Ink.muted))
            .minimumHitTarget()
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static func primary(height: CGFloat) -> PrimaryButtonStyle { PrimaryButtonStyle(height: height) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == LinkButtonStyle {
    static var quietLink: LinkButtonStyle { LinkButtonStyle() }
}

extension View {
    /// Grows the tappable area to at least 44x44 pt (`Control.c44`) without changing the
    /// visible size (UI-SPEC 1.1).
    func minimumHitTarget(_ size: CGFloat = Control.c44) -> some View {
        frame(minWidth: size, minHeight: size)
            .contentShape(Rectangle())
    }
}

#Preview("Buttons · Paper") {
    ButtonsPreview().preferredColorScheme(.light)
}

#Preview("Buttons · Night") {
    ButtonsPreview().preferredColorScheme(.dark)
}

private struct ButtonsPreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s16) {
            Button("Continue") {}.buttonStyle(.primary(height: 56))
            Button("Resume") {}.buttonStyle(.primary)
            Button("Disabled") {}.buttonStyle(.primary).disabled(true)
            HStack {
                Button("Saves · 2") {}.buttonStyle(.secondary)
                Button("Settings…") {}.buttonStyle(.secondary)
            }
            Button("Remove") {}.buttonStyle(.quietLink)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.bg)
    }
}
