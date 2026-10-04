import SwiftUI

/// Square segmented control (Sort and view, Pause › Screen). 40 pt in portrait Pause, 36 pt in
/// landscape (UI-SPEC 4.3, 4.4). Segments share a 1.5 pt ink border; the selected one is ink-filled.
struct SegmentedControl<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var height: CGFloat = Control.c40
    /// The Pause sheet sits on the always-dark shelf.
    var onShelf = false

    private var ink: Color { onShelf ? Ink.shelfInk : Ink.ink }
    private var ground: Color { onShelf ? Ink.shelf : Ink.bg }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .typeStyle(TypeScale.buttonS)
                        .foregroundStyle(selected ? ground : ink)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(selected ? ink : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                if index < options.count - 1 {
                    Rectangle().fill(ink).frame(width: Border.control)
                }
            }
        }
        .frame(height: height)
        .overlay(Rectangle().strokeBorder(ink, lineWidth: Border.control))
    }
}

#Preview("Segmented · Paper") {
    SegmentedPreview().preferredColorScheme(.light)
}

#Preview("Segmented · Night") {
    SegmentedPreview().preferredColorScheme(.dark)
}

private struct SegmentedPreview: View {
    @State private var mode = ScaleMode.integer
    @State private var view = "Covers"

    private let views: [(value: String, title: String)] = [(value: "Covers", title: "Covers"), (value: "List", title: "List")]
    private let modes: [(value: ScaleMode, title: String)] = [(value: .integer, title: "Integer · 4×"), (value: .fill, title: "Fill")]

    var body: some View {
        VStack(spacing: Spacing.s16) {
            SegmentedControl(options: views, selection: $view)
            SegmentedControl(options: modes, selection: $mode, onShelf: true)
            .padding(Spacing.s12)
            .background(Ink.shelf)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.bg)
    }
}
