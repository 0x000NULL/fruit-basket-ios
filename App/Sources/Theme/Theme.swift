import SwiftUI
import UIKit

// Hand-written half of the theme. The values live in Tokens.generated.swift
// (scripts/gen-theme.py, from the mobile tokens.json); this file gives them types and turns them
// into SwiftUI colours and fonts.

/// An sRGB colour with alpha.
struct RGBA: Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(_ hex: UInt32, alpha: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.alpha = alpha
    }

    var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: alpha) }
}

/// A colour token: one value per theme.
struct ThemeColor: Hashable, Sendable {
    var paper: RGBA
    var night: RGBA

    func value(for scheme: ColorScheme) -> RGBA { scheme == .dark ? night : paper }

    /// Follows the trait collection's interface style, so it flips with the system appearance and
    /// with `.preferredColorScheme` (the Settings override).
    var color: Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? night.uiColor : paper.uiColor })
    }
}

/// Paper / Night, plus "follow the system". Stored by Settings › Appearance.
enum AppearancePreference: String, CaseIterable, Identifiable, Sendable {
    case system
    case paper
    case night

    static let storageKey = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .paper: "Paper"
        case .night: "Night"
        }
    }

    /// For `.preferredColorScheme`: nil follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .paper: .light
        case .night: .dark
        }
    }
}

extension View {
    /// Applies the Settings › Appearance choice. Put it once at the root of each window and sheet.
    func fruitBasketAppearance() -> some View {
        modifier(AppearanceModifier())
    }
}

private struct AppearanceModifier: ViewModifier {
    @AppStorage(AppearancePreference.storageKey) private var preference: AppearancePreference = .system

    func body(content: Content) -> some View {
        content.preferredColorScheme(preference.colorScheme)
    }
}

/// SwiftUI shorthands for the colour tokens: `.foregroundStyle(Ink.muted)` and so on.
enum Ink {
    static let bg = Palette.bg.color
    static let panel = Palette.panel.color
    static let card = Palette.card.color
    static let ink = Palette.ink.color
    static let muted = Palette.muted.color
    static let rule = Palette.rule.color
    static let seed = Palette.seed.color
    static let faded = Palette.faded.color
    static let scrim = Palette.scrim.color
    static let onSeed = Palette.onSeed.color
    static let onCover = Palette.onCover.color

    /// The game shelf and the Pause sheet are always panel-night, in both themes (UI-SPEC 1.1).
    static let shelf = Color(Palette.panel.night.uiColor)
    static let shelfInk = Color(Palette.ink.night.uiColor)
    static let shelfMuted = Color(Palette.muted.night.uiColor)
    static let shelfRule = Color(Palette.rule.night.uiColor)
    static let shelfSeed = Color(Palette.seed.night.uiColor)

    /// Placeholder cover colour for a title: stable across launches (FNV-1a of the title, not
    /// `hashValue`, which is seeded per process).
    static func cover(for title: String) -> Color {
        coverToken(for: title).color
    }

    /// The cover token behind `cover(for:)` (testable: ThemeColor is Hashable, Color isn't
    /// reliably comparable once dynamic).
    static func coverToken(for title: String) -> ThemeColor {
        var h: UInt32 = 0x811C_9DC5
        for b in title.utf8 { h = (h ^ UInt32(b)) &* 0x0100_0193 }
        return Palette.covers[Int(h % UInt32(Palette.covers.count))]
    }
}
