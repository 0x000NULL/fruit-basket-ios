import SwiftUI

/// Sort and view (UI-SPEC 3.3): sort radios, Covers/List, then "Show N games". The mockup's Show
/// toggles (unverified dumps, menu-only games) need compatibility and dump lists the app doesn't
/// carry yet, so they're left out. Choices persist.
struct SortSheet: View {
    let count: Int
    @AppStorage(LauncherPrefs.sort) private var sort: LibrarySort = .recent
    @AppStorage(LauncherPrefs.layout) private var layout: LibraryLayout = .covers
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s20) {
            Text("Sort and view").typeStyle(TypeScale.titleM).foregroundStyle(Ink.ink)

            VStack(alignment: .leading, spacing: 0) {
                Text("Sort").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.muted).padding(.bottom, Spacing.s8)
                ForEach(LibrarySort.allCases) { option in
                    Button { sort = option } label: {
                        HStack(spacing: Spacing.s12) {
                            Circle()
                                .strokeBorder(Ink.ink, lineWidth: Border.strong)
                                .frame(width: 22, height: 22)
                                .overlay { if sort == option { Circle().fill(Ink.ink).frame(width: 10, height: 10) } }
                            Text(option.label).typeStyle(TypeScale.ui).foregroundStyle(Ink.ink)
                            Spacer()
                        }
                        .frame(minHeight: Control.c46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(sort == option ? .isSelected : [])
                    .accessibilityIdentifier("sort.\(option.rawValue)")
                    Rectangle().fill(Ink.rule).frame(height: Border.hairline)
                }
            }

            VStack(alignment: .leading, spacing: Spacing.s8) {
                Text("View").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.muted)
                SegmentedControl(options: LibraryLayout.allCases.map { (value: $0, title: $0.label) }, selection: $layout)
                    .accessibilityIdentifier("sort.layout")
            }

            Spacer(minLength: 0)
            Button("Show \(counted(count, "game"))") { dismiss() }
                .buttonStyle(.primary)
                .accessibilityIdentifier("sort.show")
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.bottom, Spacing.s8)
    }
}
