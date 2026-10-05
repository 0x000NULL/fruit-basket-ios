import SwiftUI

/// The four shades of a DMG palette side by side, lightest first (Olive-Pause radios).
struct PaletteSwatch: View {
    let palette: DMGPalette

    var body: some View {
        HStack(spacing: 0) {
            ForEach(palette.shades.indices, id: \.self) { i in
                Rectangle().fill(Self.color(palette.shades[i]))
            }
        }
        .accessibilityHidden(true)
    }

    static func color(_ rgb: UInt32) -> Color {
        Color(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

#Preview("Palettes · Paper") {
    PalettesPreview().preferredColorScheme(.light)
}

#Preview("Palettes · Night") {
    PalettesPreview().preferredColorScheme(.dark)
}

private struct PalettesPreview: View {
    var body: some View {
        VStack(spacing: Spacing.s10) {
            ForEach(DMGPalette.allCases) { palette in
                HStack {
                    PaletteSwatch(palette: palette).frame(width: 120, height: 22)
                    Text(palette.title).typeStyle(TypeScale.buttonM).foregroundStyle(Ink.shelfInk)
                    Text(palette.blurb).typeStyle(TypeScale.dataS).foregroundStyle(Ink.shelfMuted)
                    Spacer()
                }
            }
        }
        .padding(Spacing.s16)
        .background(Ink.shelf)
    }
}
