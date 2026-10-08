import SwiftUI

/// A fruit's own library (UI-SPEC 5), pushed from the Basket or the Game sheet, on the dark
/// shelf, with a back button.
struct FruitLibraryView: View {
    let fruit: Fruit
    let backTitle: String

    @Environment(GameStore.self) private var store
    @Environment(LibraryIndex.self) private var index
    @Environment(GameLauncher.self) private var launcher
    @Environment(\.dismiss) private var dismiss
    @Environment(ShelfTracker.self) private var shelfTracker: ShelfTracker?
    @Environment(\.launcherTab) private var launcherTab
    @State private var selected: Game?
    @State private var importing = false
    /// Olive-Library: All / Game Boy / Color (from header byte 0x143).
    @State private var colorFilter: Bool? = nil

    private var allGames: [Game] { store.games.filter { $0.fruit == fruit } }
    private var games: [Game] {
        guard fruit == .olive, let colorFilter else { return allGames }
        return allGames.filter { store.isColor($0) == colorFilter }
    }
    private var current: Game? { selected.flatMap { s in games.first { $0 == s } } ?? games.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s20) {
                header
                if fruit == .olive, !allGames.isEmpty { gbChips }
                shelf
                if let game = current {
                    console(game)
                } else {
                    emptyFacts
                }
                footer
            }
            .padding(Spacing.s16)
        }
        .background(Ink.shelf.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        // The shelf is always dark: RootView shows a light status bar while it's on screen
        // (ShelfStatusBar; it was dark-on-dark in Paper, tour shots 40h/50g, 0.7.0).
        .onAppear { shelfTracker?.shelfAppeared(in: launcherTab) }
        .onDisappear { shelfTracker?.shelfDisappeared(in: launcherTab) }
        .gameImporter(isPresented: $importing)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s10) {
            Button { dismiss() } label: {
                Text("‹ \(backTitle)").typeStyle(TypeScale.buttonS).foregroundStyle(Ink.shelfInk)
                    .minimumHitTarget()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to \(backTitle)")
            .accessibilityIdentifier("fruitLibrary.back")
            Text("01").typeStyle(TypeScale.section).foregroundStyle(Ink.shelfSeed)
            Text("Library").typeStyle(TypeScale.nameM).foregroundStyle(Ink.shelfInk)
            Spacer()
            Text("\(counted(allGames.count, "cartridge")) · \(fruit.name)/games")
                .typeStyle(TypeScale.dataS).foregroundStyle(Ink.shelfMuted)
        }
    }

    /// All N / Game Boy N / Color N. Filters the shelf in place.
    private var gbChips: some View {
        let color = allGames.filter { store.isColor($0) }.count
        let options: [(value: Bool?, title: String, count: Int?)] = [
            (value: nil, title: "All", count: allGames.count),
            (value: false, title: "Game Boy", count: allGames.count - color),
            (value: true, title: "Color", count: color),
        ]
        return ChipRow(options: options, selection: $colorFilter)
            .colorScheme(.dark) // the shelf is always dark
            .accessibilityIdentifier("fruitLibrary.gbChips")
    }

    // MARK: Shelf

    private var shelf: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.s10), GridItem(.flexible())], spacing: Spacing.s10) {
            if games.isEmpty {
                ForEach(0..<6, id: \.self) { i in
                    Rectangle()
                        .strokeBorder(Ink.shelfRule, style: StrokeStyle(lineWidth: Border.control, dash: [5, 4]))
                        .frame(height: 112)
                        .overlay {
                            if i == 0 {
                                VStack(spacing: 4) {
                                    Text("Empty").typeStyle(TypeScale.fieldLabel).foregroundStyle(Ink.shelfInk)
                                    Text("add .\(fruit.romExtensions[0]) files").typeStyle(TypeScale.dataS).foregroundStyle(Ink.shelfMuted)
                                }
                            }
                        }
                }
            } else {
                ForEach(games) { game in
                    Button { selected = game } label: {
                        ZStack(alignment: .bottomLeading) {
                            CartridgeShape().fill(Ink.cover(for: game.title))
                            if fruit == .olive {
                                Text(store.systemLabel(game))
                                    .typeStyle(TypeScale.coverSystem)
                                    .foregroundStyle(Ink.onCover.opacity(0.85))
                                    .padding(Spacing.s8)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            }
                            Text(game.title)
                                .typeStyle(TypeScale.nameXs)
                                .foregroundStyle(Ink.onCover)
                                .lineLimit(2)
                                .padding(Spacing.s10)
                        }
                        .frame(height: 96)
                        .overlay {
                            if game == current { CartridgeShape().stroke(Ink.shelfInk, lineWidth: Border.heavy) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(game.title) cartridge")
                    .accessibilityHint("Puts it in the console")
                    .accessibilityAddTraits(game == current ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("fruitLibrary.cart.\(game.title)")
                }
            }
        }
    }

    // MARK: In the console

    private func console(_ game: Game) -> some View {
        let record = index.record(for: game)
        return VStack(alignment: .leading, spacing: Spacing.s14) {
            Text("In the console").typeStyle(TypeScale.fieldLabel).foregroundStyle(Ink.shelfMuted)
            Text(game.title).typeStyle(TypeScale.heroL).foregroundStyle(Ink.shelfInk).lineLimit(3).minimumScaleFactor(0.6)
            FactRow("Last played", RelativeDay.string(record.lastPlayed), onShelf: true)
            FactRow("Play time", RelativeDay.playTime(record.playSeconds), onShelf: true)
            if fruit == .olive {
                FactRow("Palette", store.isColor(game) ? "Color game · its own colours" : DMGPalette.current(for: game).title, onShelf: true)
            }
            FactRow("Saves", "Battery saves sit beside the game as .\(fruit.saveExtension).", onShelf: true)
            HStack(spacing: Spacing.s10) {
                Button(record.lastPlayed == nil ? "Play" : "Continue") { launcher.play(game) }
                    .buttonStyle(PrimaryButtonStyle(onShelf: true))
                    .accessibilityIdentifier("fruitLibrary.continue")
            }
        }
    }

    private var emptyFacts: some View {
        VStack(alignment: .leading, spacing: Spacing.s14) {
            HStack(alignment: .center, spacing: Spacing.s16) {
                Image(fruit.spriteAsset).interpolation(.none).resizable().frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text(fruit.name).typeStyle(TypeScale.heroXL).foregroundStyle(Ink.shelfInk).minimumScaleFactor(0.5).lineLimit(1)
                    Text("Fruit Basket · No. \(fruit.number)").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.shelfSeed)
                }
            }
            FactRow("Games", "\(fruit.name)/games · empty", onShelf: true)
            FactRow("System program", fruit == .strawberry ? "Not needed — built-in BIOS" : "Not needed", onShelf: true)
            FactRow("Saves", "Battery saves sit beside the game as .\(fruit.saveExtension).", onShelf: true)
            Text("Add .\(fruit.romExtensions.joined(separator: " or .")) files from Files, or drop them into Fruit Basket › \(fruit.name) › games.")
                .typeStyle(TypeScale.bodyS).foregroundStyle(Ink.shelfMuted)
        }
    }

    private var footer: some View {
        HStack {
            Button("Add games…") { importing = true }
                .buttonStyle(SecondaryButtonStyle(onShelf: true, isOn: games.isEmpty))
                .accessibilityIdentifier("fruitLibrary.add")
            Spacer()
            Text("\(fruit.rawValue) \(fruit.coreVersion)").typeStyle(TypeScale.dataS).foregroundStyle(Ink.shelfMuted)
        }
    }
}

/// Cartridge silhouette: a rectangle with the top-right corner clipped (UI-SPEC 1.1).
struct CartridgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = min(rect.width, rect.height) * 0.18
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
