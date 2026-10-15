import SwiftUI
import UIKit

/// A save-state slot in Pause (UI-SPEC 4.3/4.4): a framebuffer thumbnail at the fruit's slot
/// aspect (GBA 3:2, NES 16:15, SNES 8:7, in portrait **and** landscape). A filled slot has a 2 pt border; an
/// empty one is a dashed 1 pt rule. The selected slot (the Save/Load target) gets the 3 pt outline.
struct StateSlotTile: View {
    let number: Int
    /// Width / height of the native picture (`Fruit.slotAspect`).
    let aspect: CGFloat
    var thumbnail: UIImage?
    var savedAt: String?
    var selected = false
    /// The tile's width, measured by the grid. On iOS 26 (iPhone 17 simulator) a tile left to
    /// size itself shrank to its content: a ~20 pt box under a label-wide tile (0.8.0 and 0.9.0
    /// tours). Nil keeps the flexible sizing, for previews.
    var width: CGFloat?

    /// The picture box sits inside the 3 pt selection outline, so it is that much narrower.
    private var boxWidth: CGFloat? {
        width.map { $0 - 2 * (selected ? Border.heavy : 0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s6) {
            Color.clear
                .aspectRatio(aspect, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(width: boxWidth, height: boxWidth.map { $0 / aspect })
                .overlay {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .interpolation(.none) // pixel art: never smooth
                            .aspectRatio(aspect, contentMode: .fill)
                    } else {
                        Text("Empty")
                            .typeStyle(TypeScale.fieldLabel)
                            .foregroundStyle(Ink.shelfMuted)
                    }
                }
                .clipped()
            .overlay {
                if thumbnail != nil {
                    Rectangle().strokeBorder(Ink.shelfInk, lineWidth: Border.strong)
                } else {
                    Rectangle().strokeBorder(Ink.shelfRule, style: StrokeStyle(lineWidth: Border.hairline, dash: [4, 3]))
                }
            }
            .padding(selected ? Border.heavy : 0)
            .overlay {
                if selected { Rectangle().strokeBorder(Ink.shelfInk, lineWidth: Border.heavy) }
            }

            // One line when it fits (the Saves sheet); otherwise the time goes under the label.
            // Squeezed into a Pause tile they wrapped mid-word: "STAT / E 1" beside "11:15 / AM".
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s6) {
                    label
                    time
                }
                VStack(alignment: .leading, spacing: 2) {
                    label
                    time
                }
            }
        }
        .frame(width: width, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(thumbnail == nil ? "State \(number), empty" : "State \(number), saved \(savedAt ?? "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var label: some View {
        Text("State \(number)")
            .typeStyle(TypeScale.fieldLabel)
            .foregroundStyle(Ink.shelfInk)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder private var time: some View {
        if let savedAt {
            Text(savedAt)
                .typeStyle(TypeScale.dataS)
                .foregroundStyle(Ink.shelfMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

extension Fruit {
    /// State-slot thumbnail aspect: the native picture, square pixels (UI-SPEC 4).
    var slotAspect: CGFloat {
        switch self {
        case .strawberry: 240.0 / 160.0 // 3:2
        case .crabapple: 256.0 / 240.0 // 16:15
        case .olive: 160.0 / 144.0 // 10:9
        case .mulberry: 256.0 / 224.0 // 8:7, the base size (hi-res frames squeeze into it)
        case .pear: 256.0 / 384.0 // 2:3, both DS screens as the frame stacks them
        case .fig: 4.0 / 3.0 // every PS1 frame fills 4:3, whatever its size
        case .coconut: 4.0 / 3.0 // the 2600's television window, 4:3
        case .kiwi: 256.0 / 240.0 // 16:15, the base size (every dot clock squeezes into it)
        case .cherry: 256.0 / 224.0 // 8:7, the Master System's TV picture (a Game Gear's: Game.slotAspect)
        case .durian: 4.0 / 3.0 // the Neo Geo's 304x224 fills 4:3
        case .plum: 4.0 / 3.0 // every Genesis frame fills 4:3
        case .kumquat: 480.0 / 272.0 // 30:17, the PSP's screen at square pixels
        case .starfruit: 4.0 / 3.0 // every N64 frame fills 4:3, whatever its size
        }
    }
}

#Preview("Slots · Paper") {
    SlotsPreview().preferredColorScheme(.light)
}

#Preview("Slots · Night") {
    SlotsPreview().preferredColorScheme(.dark)
}

private struct SlotsPreview: View {
    private let sample: UIImage = {
        let size = CGSize(width: 256, height: 240)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(red: 0.27, green: 0.38, blue: 0.31, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.94, green: 0.91, blue: 0.85, alpha: 1).setFill()
            ctx.fill(CGRect(x: 96, y: 88, width: 64, height: 64))
        }
    }()

    var body: some View {
        VStack(spacing: Spacing.s20) {
            ForEach([Fruit.strawberry, .crabapple]) { fruit in
                HStack(spacing: Spacing.s10) {
                    StateSlotTile(number: 1, aspect: fruit.slotAspect, thumbnail: sample, savedAt: "14:02", selected: true)
                    StateSlotTile(number: 2, aspect: fruit.slotAspect, thumbnail: sample, savedAt: "Oct 2")
                    StateSlotTile(number: 3, aspect: fruit.slotAspect)
                    StateSlotTile(number: 4, aspect: fruit.slotAspect)
                }
            }
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.shelf)
    }
}
