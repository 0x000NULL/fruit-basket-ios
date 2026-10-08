import SwiftUI

/// Library (UI-SPEC 3.1): header with the lockup and Find, filter chips (filter in place),
/// Continue card, "All games · N" with the Sort and view link, and the cover grid or list.
/// With no games at all it shows First run (3.4).
struct LibraryView: View {
    @Binding var path: [LibraryRoute]

    @Environment(GameStore.self) private var store
    @Environment(LibraryIndex.self) private var index
    @Environment(GameLauncher.self) private var launcher

    @AppStorage(LauncherPrefs.sort) private var sort: LibrarySort = .recent
    @AppStorage(LauncherPrefs.layout) private var layout: LibraryLayout = .covers
    @AppStorage(LauncherPrefs.filter) private var filterRaw = ""
    @AppStorage(LauncherPrefs.hiddenFruits) private var hiddenRaw = ""

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var searching = false
    @State private var search = ""
    @State private var sheetGame: Game?
    @State private var showingSort = false
    @State private var removing: Game?

    private var query: LibraryQuery {
        LibraryQuery(filter: Fruit(rawValue: filterRaw), search: search, sort: sort, hidden: LauncherPrefs.parseHidden(hiddenRaw))
    }

    var body: some View {
        Group {
            if store.games.isEmpty {
                FirstRunView(path: $path)
            } else {
                library
            }
        }
        .background(Ink.bg)
        // Paper behind the status bar, as on the Basket: scrolled covers don't run under the
        // clock, and the grid still scrolls to the very top.
        .overlay(alignment: .top) {
            Ink.bg.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false)
        }
        .toolbar(.hidden, for: .navigationBar)
        // At accessibility text sizes the sheet opens at full height (its content scrolls).
        .fbSheet(
            isPresented: Binding(get: { sheetGame != nil }, set: { if !$0 { sheetGame = nil } }),
            heights: dynamicTypeSize.isAccessibilitySize ? [] : [690],
            allowsLarge: true
        ) {
            if let game = sheetGame {
                GameSheet(game: game, openLibrary: { fruit in
                    sheetGame = nil
                    path.append(.fruit(fruit))
                })
            }
        }
        .fbSheet(isPresented: $showingSort, heights: [520]) {
            SortSheet(count: query.apply(store.games, record: index.record).count)
        }
        .removeGameDialog($removing)
    }

    private var library: some View {
        let games: [Game] = query.apply(store.games, record: index.record)
        let counts = query.counts(store.games)
        let hidden: Set<Fruit> = LauncherPrefs.parseHidden(hiddenRaw)
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s26) {
                header
                ChipRow(
                    options: chipOptions(all: counts.all, byFruit: counts.byFruit, hidden: hidden),
                    selection: Binding(get: { Fruit(rawValue: filterRaw) }, set: { filterRaw = $0?.rawValue ?? "" })
                )
                .accessibilityIdentifier("library.chips")

                if let game = query.continueGame(store.games, record: index.record), search.isEmpty {
                    ContinueCard(game: game, image: index.cover(for: game), lastPlayed: index.record(for: game).lastPlayed) {
                        launcher.play(game)
                    }
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("All games · \(games.count)")
                        .typeStyle(TypeScale.section)
                        .foregroundStyle(Ink.ink)
                    Spacer()
                    Button("\(sort.label) · \(layout.label)") { showingSort = true }
                        .buttonStyle(.quietLink)
                        .accessibilityIdentifier("library.sortLink")
                }

                if games.isEmpty {
                    Text(search.isEmpty ? "No games here yet." : "Nothing matches “\(search)”.")
                        .typeStyle(TypeScale.body)
                        .foregroundStyle(Ink.muted)
                } else if layout == .covers {
                    coverGrid(games)
                } else {
                    gameList(games)
                }
            }
            .padding(.horizontal, Spacing.s16)
            .padding(.bottom, Spacing.s26)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: Spacing.s12) {
            HStack {
                Image("lockup")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 30)
                    .accessibilityLabel("Fruit Basket")
                Spacer()
                Button {
                    withAnimation { searching.toggle() }
                    if !searching { search = "" }
                } label: {
                    Image(systemName: searching ? "xmark" : "magnifyingglass")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Ink.ink)
                        .frame(width: Control.c44, height: Control.c44)
                        .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: Border.strong))
                }
                .accessibilityLabel(searching ? "Close Find" : "Find")
                .accessibilityIdentifier("library.find")
            }
            if searching {
                TextField("Title, fruit, console or .ext", text: $search)
                    .typeStyle(TypeScale.find)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.vertical, Spacing.s8)
                    .overlay(alignment: .bottom) { Rectangle().fill(Ink.ink).frame(height: Border.strong) }
                    .accessibilityIdentifier("library.search")
            }
        }
        .padding(.top, Spacing.s8)
        .padding(.bottom, Spacing.s12)
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.ink).frame(height: Border.heavy) }
    }

    // MARK: Grid and list

    private func coverGrid(_ games: [Game]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.s16, alignment: .top)], spacing: Spacing.s20) {
            ForEach(games) { game in
                Button { sheetGame = game } label: {
                    VStack(alignment: .leading, spacing: Spacing.s8) {
                        CoverView(game: game, image: index.cover(for: game), system: store.systemLabel(game))
                            .frame(height: 190)
                        Text(game.title)
                            .typeStyle(TypeScale.nameXs)
                            .foregroundStyle(Ink.ink)
                            .lineLimit(1)
                        Text(caption(game))
                            .typeStyle(TypeScale.dataS)
                            .foregroundStyle(Ink.muted)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // 226 pt in the mockup; grows with large text instead of truncating.
                    .frame(minHeight: 226, alignment: .top)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(game.title), \(game.fruit.name), \(caption(game))")
                .accessibilityHint("Opens the game's details")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("library.cover.\(game.title)")
                .contextMenu { menu(game) }
            }
        }
    }

    private func gameList(_ games: [Game]) -> some View {
        VStack(spacing: 0) {
            ForEach(games) { game in
                Button { sheetGame = game } label: {
                    HStack(spacing: Spacing.s14) {
                        CoverView(game: game, image: index.cover(for: game), compact: true)
                            .frame(width: 40, height: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(game.title).typeStyle(TypeScale.nameS).foregroundStyle(Ink.ink).lineLimit(1)
                            Text("\(game.fruit.name) · \(caption(game))").typeStyle(TypeScale.dataS).foregroundStyle(Ink.muted)
                        }
                        Spacer()
                    }
                    .frame(minHeight: 64)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(game.title), \(game.fruit.name), \(caption(game))")
                .accessibilityHint("Opens the game's details")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("library.row.\(game.title)")
                .contextMenu { menu(game) }
                Rectangle().fill(Ink.rule).frame(height: Border.hairline)
            }
        }
    }

    /// All N / Strawberry N / Crabapple N (fruits hidden in the Basket get no chip).
    private func chipOptions(all: Int, byFruit: [Fruit: Int], hidden: Set<Fruit>) -> [(value: Fruit?, title: String, count: Int?)] {
        var options: [(value: Fruit?, title: String, count: Int?)] = [(value: nil, title: "All", count: all)]
        for fruit in Fruit.allCases where !hidden.contains(fruit) {
            options.append((value: fruit, title: fruit.name, count: byFruit[fruit] ?? 0))
        }
        return options
    }

    @ViewBuilder
    private func menu(_ game: Game) -> some View {
        Button { launcher.play(game) } label: { Label("Play", systemImage: "play.fill") }
        Button(role: .destructive) { removing = game } label: { Label("Remove…", systemImage: "trash") }
    }

    private func caption(_ game: Game) -> String {
        let record = index.record(for: game)
        return record.lastPlayed == nil ? "not played yet" : RelativeDay.string(record.lastPlayed)
    }
}

/// "Continue" card (UI-SPEC 3.1): panel fill, 2 pt border, 52x64 cover, title, fruit · when,
/// and a 48 pt play button. The card and the button both resume the game.
struct ContinueCard: View {
    let game: Game
    let image: UIImage?
    let lastPlayed: Date?
    let play: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s10) {
            Text("Continue").typeStyle(TypeScale.section).foregroundStyle(Ink.ink)
            Button(action: play) {
                HStack(spacing: Spacing.s14) {
                    CoverView(game: game, image: image, compact: true)
                        .frame(width: 52, height: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Last played").typeStyle(TypeScale.fieldLabel).foregroundStyle(Ink.muted)
                        Text(game.title).typeStyle(TypeScale.nameS).foregroundStyle(Ink.ink).lineLimit(2)
                        Text("\(game.fruit.name) · \(RelativeDay.string(lastPlayed))").typeStyle(TypeScale.dataS).foregroundStyle(Ink.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Ink.bg)
                        .frame(width: 48, height: 48)
                        .background(Ink.ink)
                }
                .padding(Spacing.s12)
                .background(Ink.panel)
                .overlay(Rectangle().strokeBorder(Ink.ink, lineWidth: Border.strong))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Continue \(game.title)")
            .accessibilityIdentifier("library.continue")
        }
    }
}

extension View {
    /// Remove… confirmation (UI-SPEC 3.2): the ROM, with "Also delete saves and states" off by
    /// default.
    func removeGameDialog(_ game: Binding<Game?>) -> some View {
        modifier(RemoveGameDialog(game: game))
    }
}

private struct RemoveGameDialog: ViewModifier {
    @Binding var game: Game?
    @Environment(GameLauncher.self) private var launcher
    @State private var alsoSaves = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(get: { game != nil }, set: { if !$0 { game = nil } })) {
            if let target = game {
                VStack(alignment: .leading, spacing: Spacing.s16) {
                    Text("Remove \(target.title)?").typeStyle(TypeScale.titleM).foregroundStyle(Ink.ink)
                    Text("The game file is deleted from Fruit Basket.")
                        .typeStyle(TypeScale.body).foregroundStyle(Ink.muted)
                    Toggle("Also delete saves and states", isOn: $alsoSaves)
                        .typeStyle(TypeScale.ui)
                        .tint(Ink.seed)
                        .accessibilityIdentifier("remove.alsoSaves")
                    Button("Remove") {
                        launcher.remove(target, alsoSaves: alsoSaves)
                        alsoSaves = false
                        game = nil
                    }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("remove.confirm")
                    Button("Cancel") { game = nil }.buttonStyle(.quietLink)
                }
                .padding(Spacing.s20)
                .presentationDetents([.height(320)])
                .presentationCornerRadius(0)
                .presentationBackground(Ink.bg)
                .fruitBasketAppearance()
            }
        }
    }
}
