import SwiftUI
import UIKit

/// A game cover (UI-SPEC 3.1): the captured title frame if there is one, otherwise a placeholder
/// in the title's cover-NN colour under a 135° hatch (1 px rgba(0,0,0,0.12) every 15 px), with the
/// console in cover-system and the title in cover-title, both in on-cover.
struct CoverView: View {
    let game: Game
    var image: UIImage?
    /// Small covers (Continue card, list rows) drop the text.
    var compact = false
    /// Console label; Olive games pass "GB" or "GBC" (`GameStore.systemLabel`).
    var system: String?

    private var systemText: String { system ?? game.fruit.system }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                Ink.cover(for: game.title)
                HatchPattern()
                if !compact {
                    VStack(alignment: .leading) {
                        Text(systemText)
                            .typeStyle(TypeScale.coverSystem)
                            .foregroundStyle(Ink.onCover.opacity(0.85))
                        Spacer(minLength: 0)
                        Text(game.title)
                            .typeStyle(TypeScale.coverTitle)
                            .foregroundStyle(Ink.onCover)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(Spacing.s10)
                }
            }
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.title), \(systemText)")
    }
}

/// 135° hatch: 1 px dark lines every 15 px.
struct HatchPattern: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 15
            }
            context.stroke(path, with: .color(.black.opacity(0.12)), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

#Preview("Covers · Paper") {
    CoversPreview().preferredColorScheme(.light)
}

#Preview("Covers · Night") {
    CoversPreview().preferredColorScheme(.dark)
}

private struct CoversPreview: View {
    var body: some View {
        HStack(spacing: Spacing.s16) {
            CoverView(game: Game(fruit: .strawberry, url: URL(fileURLWithPath: "/x/Advance Wars.gba")))
            CoverView(game: Game(fruit: .crabapple, url: URL(fileURLWithPath: "/x/Kirby's Adventure.nes")))
        }
        .frame(height: 180)
        .padding(Spacing.s16)
        .background(Ink.bg)
    }
}
