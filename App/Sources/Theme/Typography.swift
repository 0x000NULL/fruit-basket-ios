import CoreText
import SwiftUI
import UIKit

/// The four bundled families (UI-SPEC 1.2). All are OFL 1.1; the licence texts sit beside the
/// font files in App/Resources/Fonts and are listed under UIAppFonts in project.yml.
enum FontFamily: Sendable {
    case display // Archivo, variable: wght 100-900, wdth 62-125
    case serif // Source Serif 4, variable: wght 200-900, opsz 8-60
    case mono // IBM Plex Mono, Regular + Medium
    case pixel // Silkscreen, Regular + Bold; multiples of 8 pt only

    /// UIKit text style whose Dynamic Type curve the family follows.
    var textStyle: UIFont.TextStyle {
        switch self {
        case .display: .headline
        case .serif: .body
        case .mono: .footnote
        case .pixel: .body
        }
    }
}

/// One type style from the token file.
struct TypeToken: Hashable, Sendable {
    var family: FontFamily
    /// Points at the default content size.
    var size: CGFloat
    /// Line height as a multiple of the size.
    var lineHeight: CGFloat
    var weight: Int
    /// Letter spacing in em.
    var tracking: CGFloat
    var uppercase: Bool
    /// Archivo width axis (72 for display titles, 100 otherwise).
    var width: CGFloat

    /// Same style at another size: the comps use off-scale 44/52 pt headings (UI-SPEC 1.1).
    func sized(_ size: CGFloat) -> TypeToken {
        var copy = self
        copy.size = size
        return copy
    }
}

extension TypeScale {
    /// Off-scale sizes the comps use, named instead of written as literals (UI-SPEC 1.1).
    static let heroL = titleXl.sized(44) // "Add your games", Strawberry library title
    static let heroXL = titleXl.sized(52) // "Crabapple" on the empty library
    static let turbo = fieldLabel.sized(9) // Turbo toggle labels
    static let pause = ingame.sized(16) // Silkscreen fruit name in Pause
}

enum Typography {
    /// Display and label styles stop growing at 1.3x (UI-SPEC 1.3); pixel type never scales.
    static let displayScaleCap: CGFloat = 1.3

    private static let wght = 0x7767_6874 // 'wght'
    private static let wdth = 0x7764_7468 // 'wdth'
    private static let opsz = 0x6F70_737A // 'opsz'

    /// A UIFont for the token at the current Dynamic Type size.
    static func uiFont(_ token: TypeToken, traits: UITraitCollection? = nil) -> UIFont {
        let base = baseFont(token)
        switch token.family {
        case .pixel:
            return base
        case .display:
            return UIFontMetrics(forTextStyle: token.family.textStyle)
                .scaledFont(for: base, maximumPointSize: token.size * displayScaleCap, compatibleWith: traits)
        case .serif, .mono:
            return UIFontMetrics(forTextStyle: token.family.textStyle).scaledFont(for: base, compatibleWith: traits)
        }
    }

    /// The token's font at its nominal size, before Dynamic Type.
    static func baseFont(_ token: TypeToken) -> UIFont {
        switch token.family {
        case .display:
            return variable("Archivo-SemiBold", size: token.size, axes: [wght: token.weight, wdth: token.width])
        case .serif:
            return variable("SourceSerif4Roman-Regular", size: token.size, axes: [wght: token.weight, opsz: min(max(token.size, 8), 60)])
        case .mono:
            return named(token.weight >= 500 ? "IBMPlexMono-Medium" : "IBMPlexMono-Regular", size: token.size)
        case .pixel:
            return named(token.weight >= 700 ? "Silkscreen-Bold" : "Silkscreen-Regular", size: token.size)
        }
    }

    private static func named(_ name: String, size: CGFloat) -> UIFont {
        UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
    }

    private static func variable(_ name: String, size: CGFloat, axes: [Int: Any]) -> UIFont {
        let attrs: [UIFontDescriptor.AttributeName: Any] = [
            .name: name,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes,
        ]
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: attrs), size: size)
    }

    /// Every PostScript name the app loads; ThemeTests checks each is registered via UIAppFonts.
    static let bundledFontNames = [
        "Archivo-SemiBold",
        "SourceSerif4Roman-Regular",
        "IBMPlexMono-Regular",
        "IBMPlexMono-Medium",
        "Silkscreen-Regular",
        "Silkscreen-Bold",
    ]
}

extension Font {
    /// `Font.token(TypeScale.nameM)`.
    static func token(_ token: TypeToken) -> Font {
        Font(Typography.uiFont(token))
    }
}

extension View {
    /// Applies a type token: font, tracking, line spacing and case (UI-SPEC 1.1).
    func typeStyle(_ token: TypeToken) -> some View {
        modifier(TypeStyleModifier(token: token))
    }
}

private struct TypeStyleModifier: ViewModifier {
    let token: TypeToken
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        // Re-evaluated when Dynamic Type changes (the environment read makes the dependency).
        let _ = dynamicTypeSize
        let font = Typography.uiFont(token)
        content
            .font(Font(font))
            .tracking(token.tracking * font.pointSize)
            .lineSpacing(max(0, token.lineHeight * font.pointSize - font.lineHeight))
            .textCase(token.uppercase ? .uppercase : nil)
    }
}
