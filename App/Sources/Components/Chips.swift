import SwiftUI

/// Filter chip (UI-SPEC 3.1): 36 pt visible, 44 pt hit. Selected is ink-filled with bg text;
/// the others are outlined in ink.
struct Chip: View {
    let title: String
    var count: Int?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s6) {
                Text(title)
                if let count {
                    Text("\(count)").monospacedDigit()
                }
            }
            .typeStyle(TypeScale.buttonS)
            .foregroundStyle(selected ? Ink.bg : Ink.ink)
            .padding(.horizontal, Spacing.s12)
            .frame(height: Control.c36)
            .background(selected ? Ink.ink : Color.clear)
            .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: Border.control))
            .minimumHitTarget()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row of single-select chips over any hashable value.
struct ChipRow<Value: Hashable>: View {
    let options: [(value: Value, title: String, count: Int?)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s6) {
                ForEach(options.indices, id: \.self) { i in
                    let option = options[i]
                    Chip(title: option.title, count: option.count, selected: option.value == selection) {
                        selection = option.value
                    }
                }
            }
        }
    }
}

#Preview("Chips · Paper") {
    ChipsPreview().preferredColorScheme(.light)
}

#Preview("Chips · Night") {
    ChipsPreview().preferredColorScheme(.dark)
}

private struct ChipsPreview: View {
    @State private var filter: Fruit? = nil

    private let options: [(value: Fruit?, title: String, count: Int?)] = [
        (value: nil, title: "All", count: 12),
        (value: .strawberry, title: "Strawberry", count: 6),
        (value: .crabapple, title: "Crabapple", count: 0),
    ]

    var body: some View {
        ChipRow(options: options, selection: $filter)
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.bg)
    }
}
