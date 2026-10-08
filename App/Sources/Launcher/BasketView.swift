import SwiftUI

/// Basket (UI-SPEC 3.5): a catalogue of the fruits built into the app and the ones still
/// growing. Nothing installs or updates here; new fruits arrive with app updates.
struct BasketView: View {
    @Environment(GameStore.self) private var store
    @AppStorage(LauncherPrefs.hiddenFruits) private var hiddenRaw = ""
    @State private var search = ""
    @State private var growingInfo: GrowingFruit?

    private var builtIn: [Fruit] {
        Fruit.allCases.filter { matches($0.name, $0.system, $0.romExtensions.joined(separator: " ")) }
    }

    private var growing: [GrowingFruit] {
        GrowingFruit.all.filter { matches($0.name, $0.console, "") }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s28) {
                VStack(alignment: .leading, spacing: Spacing.s12) {
                    Text("Basket").typeStyle(TypeScale.titleL).foregroundStyle(Ink.ink)
                    TextField("Fruit, console or .ext", text: $search)
                        .typeStyle(TypeScale.find)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.vertical, Spacing.s8)
                        .overlay(alignment: .bottom) { Rectangle().fill(Ink.ink).frame(height: Border.strong) }
                        .accessibilityIdentifier("basket.search")
                }
                .padding(.bottom, Spacing.s12)
                .overlay(alignment: .bottom) { Rectangle().fill(Ink.ink).frame(height: Border.heavy) }

                if !builtIn.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s10) {
                        Text("Built in · \(builtIn.count)").typeStyle(TypeScale.section).foregroundStyle(Ink.ink)
                        ForEach(builtIn) { fruit in
                            BuiltInCard(fruit: fruit, games: store.games.filter { $0.fruit == fruit }.count, shown: shownBinding(fruit))
                        }
                    }
                }

                if !growing.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s10) {
                        Text("Still growing · \(growing.count)").typeStyle(TypeScale.section).foregroundStyle(Ink.ink)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s6), count: 3), spacing: Spacing.s6) {
                            ForEach(growing) { fruit in
                                Button { growingInfo = fruit } label: { GrowingTile(fruit: fruit) }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("basket.growing.\(fruit.name)")
                                    .popover(item: Binding(get: { growingInfo == fruit ? fruit : nil }, set: { growingInfo = $0 })) { item in
                                        Text("\(item.name) is still growing — it'll arrive in an app update.")
                                            .typeStyle(TypeScale.ui)
                                            .foregroundStyle(Ink.ink)
                                            .padding(Spacing.s16)
                                            .frame(maxWidth: 260)
                                            .presentationCompactAdaptation(.popover)
                                    }
                            }
                        }
                    }
                }
            }
            .padding(Spacing.s16)
        }
        .background(Ink.bg)
        // Paper behind the status bar, so scrolled cards don't run under the clock. A backing,
        // not an inset: the list still scrolls to the very top (tour shot 50i).
        .overlay(alignment: .top) {
            Ink.bg.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func matches(_ fields: String...) -> Bool {
        let n = search.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !n.isEmpty else { return true }
        return fields.contains { $0.range(of: n, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    private func shownBinding(_ fruit: Fruit) -> Binding<Bool> {
        Binding(
            get: { !LauncherPrefs.parseHidden(hiddenRaw).contains(fruit) },
            set: { shown in
                var hidden = LauncherPrefs.parseHidden(hiddenRaw)
                if shown { hidden.remove(fruit) } else { hidden.insert(fruit) }
                hiddenRaw = LauncherPrefs.serializeHidden(hidden)
            }
        )
    }
}

/// A built-in fruit: icon, No. N + console, name, "built in · core <version>", game count, the
/// Show in Library toggle, and a push to that fruit's library.
private struct BuiltInCard: View {
    let fruit: Fruit
    let games: Int
    @Binding var shown: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s12) {
            NavigationLink(value: LibraryRoute.fruit(fruit)) {
                HStack(spacing: Spacing.s14) {
                    Image(fruit.iconAsset).resizable().interpolation(.none).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No. \(fruit.number)  \(fruit.consoles)").typeStyle(TypeScale.cardNumber).foregroundStyle(Ink.seed)
                        Text(fruit.name).typeStyle(TypeScale.nameM).foregroundStyle(Ink.ink)
                        Text("built in · core \(fruit.coreVersion)").typeStyle(TypeScale.dataS).foregroundStyle(Ink.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(games)").typeStyle(TypeScale.nameM).foregroundStyle(Ink.ink)
                        Text(games == 1 ? "game" : "games").typeStyle(TypeScale.fieldLabel).foregroundStyle(Ink.muted)
                    }
                    Image(systemName: "chevron.right").foregroundStyle(Ink.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("basket.fruit.\(fruit.rawValue)")

            Toggle("Show in Library", isOn: $shown)
                .typeStyle(TypeScale.ui)
                .foregroundStyle(Ink.ink)
                .tint(Ink.ink)
                .accessibilityIdentifier("basket.show.\(fruit.rawValue)")
        }
        .padding(.horizontal, Spacing.s14)
        .padding(.vertical, Spacing.s12)
        .background(Ink.card)
        .overlay(Rectangle().strokeBorder(Ink.rule, lineWidth: Border.hairline))
    }
}

/// A Still-growing tile: dashed rule border, icon, name, console (UI-SPEC 3.5).
private struct GrowingTile: View {
    let fruit: GrowingFruit

    var body: some View {
        VStack(spacing: Spacing.s6) {
            Image(fruit.iconAsset).resizable().interpolation(.none).frame(width: 44, height: 44).opacity(0.7)
            Text(fruit.name).typeStyle(TypeScale.nameXs).foregroundStyle(Ink.ink)
            Text(fruit.console).typeStyle(TypeScale.dataS).foregroundStyle(Ink.faded)
        }
        .frame(maxWidth: .infinity, minHeight: 112)
        .overlay(Rectangle().strokeBorder(Ink.rule, style: StrokeStyle(lineWidth: Border.control, dash: [5, 4])))
        .contentShape(Rectangle())
    }
}
