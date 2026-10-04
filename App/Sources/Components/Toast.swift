import SwiftUI
import UIKit

/// Status toast (UI-SPEC 4.1, 4.5, 4.6): "save written · 14:02", "State 1 saved … Undo",
/// "[controller] connected · touch controls hidden". Panel fill, 2 pt ink border, optional
/// thumbnail and action.
struct Toast: View {
    let title: String
    var detail: String?
    var thumbnail: UIImage?
    /// Thumbnail aspect (Saved toast: GBA 54x36, NES 38x36).
    var thumbnailAspect: CGFloat = 3.0 / 2.0
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.s12) {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(thumbnailAspect, contentMode: .fill)
                    .frame(width: 36 * thumbnailAspect, height: 36)
                    .clipped()
                    .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: Border.hairline))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .typeStyle(TypeScale.buttonM)
                if let detail {
                    Text(detail)
                        .typeStyle(TypeScale.dataS)
                        .foregroundStyle(Ink.muted)
                }
            }
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .accessibilityIdentifier("toast.action")
                    .buttonStyle(.secondary)
            }
        }
        .foregroundStyle(Ink.ink)
        .padding(.horizontal, Spacing.s14)
        .padding(.vertical, Spacing.s10)
        .background(Ink.panel)
        .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: Border.strong))
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Shows `toast` at the bottom for `seconds` (UI-SPEC 4.5: 4 s), then clears the binding.
    func toast<T: Equatable>(_ item: Binding<T?>, seconds: Double = 4, @ViewBuilder content: @escaping (T) -> Toast) -> some View {
        modifier(ToastModifier(item: item, seconds: seconds, content: content))
    }
}

private struct ToastModifier<T: Equatable>: ViewModifier {
    @Binding var item: T?
    let seconds: Double
    let content: (T) -> Toast

    func body(content base: Content) -> some View {
        base.overlay(alignment: .bottom) {
            if let item {
                content(item)
                    .padding(.horizontal, Spacing.s16)
                    .padding(.bottom, Spacing.s16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: item) {
                        try? await Task.sleep(for: .seconds(seconds))
                        withAnimation { self.item = nil }
                    }
            }
        }
        .animation(.easeOut(duration: 0.2), value: item)
    }
}

#Preview("Toasts · Paper") {
    ToastsPreview().preferredColorScheme(.light)
}

#Preview("Toasts · Night") {
    ToastsPreview().preferredColorScheme(.dark)
}

private struct ToastsPreview: View {
    var body: some View {
        VStack(spacing: Spacing.s12) {
            Toast(title: "save written · 14:02")
            Toast(
                title: "State 1 saved",
                detail: "14:02 · replaced Oct 2",
                thumbnail: UIGraphicsImageRenderer(size: CGSize(width: 240, height: 160)).image { ctx in
                    UIColor.systemTeal.setFill()
                    ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 160))
                },
                actionTitle: "Undo",
                action: {}
            )
            Toast(title: "8BitDo Pro 2 connected · touch controls hidden")
        }
        .padding(Spacing.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.bg)
    }
}
