import SwiftUI

/// A fact: field label over a value (Game sheet facts, fruit library "In the console").
struct FactRow<Value: View>: View {
    let label: String
    @ViewBuilder let value: () -> Value
    var onShelf = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s6) {
            Text(label)
                .typeStyle(TypeScale.fieldLabel)
                .foregroundStyle(onShelf ? Ink.shelfMuted : Ink.muted)
            value()
                .foregroundStyle(onShelf ? Ink.shelfInk : Ink.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension FactRow where Value == Text {
    /// Plain sentence value (body-s).
    init(_ label: String, _ value: String, onShelf: Bool = false) {
        self.label = label
        self.value = { Text(value) }
        self.onShelf = onShelf
    }
}

/// Value styles for `FactRow`.
extension Text {
    /// Sentences inside fact cells.
    func factSentence() -> some View { typeStyle(TypeScale.bodyS) }
    /// Paths, builds, versions (IBM Plex Mono).
    func factData() -> some View { typeStyle(TypeScale.data) }
}

/// A path that wraps after each "/" instead of mid-word: "Strawberry/games/hello.gba" can
/// break at the slashes (a zero-width space follows each one).
func breakablePath(_ path: String) -> String {
    path.replacingOccurrences(of: "/", with: "/\u{200B}")
}

/// Facts laid out in a two-column grid, with hairline rules between rows (Game sheet). At
/// accessibility text sizes it becomes one column so long values have room.
struct FactGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        let column = GridItem(.flexible(), alignment: .topLeading)
        return dynamicTypeSize.isAccessibilitySize ? [column] : [column, column]
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.s14) {
            content()
        }
        .padding(.top, Spacing.s14)
        .overlay(alignment: .top) { Rectangle().fill(Ink.rule).frame(height: Border.hairline) }
    }
}

#Preview("Facts · Paper") {
    FactsPreview().preferredColorScheme(.light)
}

#Preview("Facts · Night") {
    FactsPreview().preferredColorScheme(.dark)
}

private struct FactsPreview: View {
    var body: some View {
        VStack(spacing: Spacing.s20) {
            FactGrid {
                FactRow("Last played", "today")
                FactRow("Play time", "3:12")
                FactRow(label: "Dump") { Text("Verified · matches No-Intro").factSentence() }
                FactRow(label: "File") { Text("Strawberry/games/advance-wars.gba").factData() }
            }
            FactRow("Saves", "Written beside the game as .sav.", onShelf: true)
                .padding(Spacing.s16)
                .background(Ink.shelf)
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Ink.bg)
    }
}
