import SwiftUI

enum LauncherTab: String, CaseIterable, Identifiable {
    case library
    case basket
    case settings

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// The launcher (UI-SPEC 2): Library · Basket · Settings with the mockup's tab bar (84 pt
/// including the home-indicator inset, nav labels, 3 pt active underline, no badge). Play is a
/// full-screen cover over whichever tab launched it.
struct RootView: View {
    @Environment(GameLauncher.self) private var launcher
    @State private var tab: LauncherTab = .library
    @State private var shelf = ShelfTracker()

    /// The dark shelf is on screen: the selected tab shows a fruit library and no game is up
    /// (play hides the status bar itself).
    private var shelfShowing: Bool { shelf.tabs.contains(tab) && launcher.playing == nil }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Keep each tab alive (and its navigation stack) while switching.
                LibraryTab().tabVisible(tab == .library).environment(\.launcherTab, .library)
                BasketTab().tabVisible(tab == .basket).environment(\.launcherTab, .basket)
                SettingsTab().tabVisible(tab == .settings).environment(\.launcherTab, .settings)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            tabBar
        }
        .background(Ink.bg.ignoresSafeArea())
        .environment(shelf)
        .onChange(of: shelfShowing, initial: true) { _, light in ShelfStatusBar.set(light: light) }
        .fullScreenCover(item: Binding(get: { launcher.playing }, set: { if $0 == nil { launcher.quit() } })) { session in
            PlayScreen(session: session) { launcher.quit() }
                .fruitBasketAppearance()
        }
        .alert("Can't open this game", isPresented: Binding(get: { launcher.failure != nil }, set: { if !$0 { launcher.failure = nil } })) {
            Button("OK") { launcher.failure = nil }
        } message: {
            Text(launcher.failure ?? "")
        }
    }

    private var tabBar: some View {
        HStack(spacing: Spacing.s2) {
            ForEach(LauncherTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    VStack(spacing: Spacing.s8) {
                        Text(item.title)
                            .typeStyle(TypeScale.nav)
                            .foregroundStyle(tab == item ? Ink.ink : Ink.muted)
                        Rectangle()
                            .fill(tab == item ? Ink.ink : Color.clear)
                            .frame(height: Border.heavy)
                    }
                    .frame(maxWidth: .infinity, minHeight: Control.c44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab.\(item.rawValue)")
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, Spacing.s16)
        .padding(.top, Spacing.s10)
        .background(Ink.bg)
        .overlay(alignment: .top) { Rectangle().fill(Ink.rule).frame(height: Border.hairline) }
    }
}

/// Library tab: its own navigation stack, so fruit libraries push with a back button.
private struct LibraryTab: View {
    @State private var path: [LibraryRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            LibraryView(path: $path)
                .navigationDestination(for: LibraryRoute.self) { route in
                    switch route {
                    case .fruit(let fruit): FruitLibraryView(fruit: fruit, backTitle: "Library")
                    }
                }
        }
    }
}

private struct BasketTab: View {
    var body: some View {
        NavigationStack {
            BasketView()
                .navigationDestination(for: LibraryRoute.self) { route in
                    switch route {
                    case .fruit(let fruit): FruitLibraryView(fruit: fruit, backTitle: "Basket")
                    }
                }
        }
    }
}

private struct SettingsTab: View {
    var body: some View {
        NavigationStack {
            SettingsView()
        }
    }
}

enum LibraryRoute: Hashable {
    case fruit(Fruit)
}

private extension View {
    /// Inactive tabs stay alive (keeping their navigation stacks) but are invisible, untouchable
    /// and out of the accessibility tree.
    func tabVisible(_ visible: Bool) -> some View {
        opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }
}
