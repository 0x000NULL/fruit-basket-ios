import SwiftUI

/// Sheet chrome from the mockups (UI-SPEC 3.2, 3.3, 4.3): a grabber, an optional Close link,
/// a 3 pt top rule, square corners, and the token scrim. Use it through `fbSheet`.
struct SheetChrome<Content: View>: View {
    var showsClose = true
    /// The Pause sheet is panel-night in both themes.
    var onShelf = false
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Capsule()
                    .fill(onShelf ? Ink.shelfRule : Ink.rule)
                    .frame(width: 40, height: 4)
                if showsClose {
                    HStack {
                        Spacer()
                        Button("Close") { dismiss() }
                            .buttonStyle(.quietLink)
                    }
                }
            }
            .frame(height: Control.c44)
            .padding(.horizontal, Spacing.s16)

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.bottom, Spacing.s8)
        .background(onShelf ? Ink.shelf : Ink.bg)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(onShelf ? Ink.shelfInk : Ink.ink)
                .frame(height: onShelf ? Border.strong : Border.heavy)
        }
    }
}

extension View {
    /// A bottom sheet in the Fruit Basket style. `heights` are the mockup heights in points
    /// (Game sheet 690, Sort and view 640, Pause 520), plus `.large` when content may grow.
    func fbSheet<SheetContent: View>(
        isPresented: Binding<Bool>,
        heights: [CGFloat],
        allowsLarge: Bool = false,
        showsClose: Bool = true,
        onShelf: Bool = false,
        @ViewBuilder content: @escaping () -> SheetContent
    ) -> some View {
        sheet(isPresented: isPresented) {
            SheetChrome(showsClose: showsClose, onShelf: onShelf, content: content)
                .presentationDetents(Set(heights.map { PresentationDetent.height($0) } + (allowsLarge ? [.large] : [])))
                .presentationDragIndicator(.hidden) // SheetChrome draws its own grabber
                .presentationCornerRadius(0)
                .presentationBackground(onShelf ? Ink.shelf : Ink.bg)
                .fruitBasketAppearance()
        }
    }
}

#Preview("Sheet · Paper") {
    SheetPreview().preferredColorScheme(.light)
}

#Preview("Sheet · Night") {
    SheetPreview().preferredColorScheme(.dark)
}

private struct SheetPreview: View {
    @State private var shown = true

    var body: some View {
        Button("Show sheet") { shown = true }
            .buttonStyle(.primary)
            .padding(Spacing.s16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Ink.bg)
            .fbSheet(isPresented: $shown, heights: [640]) {
                VStack(alignment: .leading, spacing: Spacing.s16) {
                    Text("Sort and view").typeStyle(TypeScale.titleM)
                    FactRow("Sort", "Recent")
                    Button("Show 12 games") { shown = false }.buttonStyle(.primary)
                }
                .padding(.horizontal, Spacing.s16)
            }
    }
}
