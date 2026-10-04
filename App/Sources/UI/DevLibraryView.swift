import SwiftUI

/// M2 stand-in for the launcher: lists imported games, imports more, opens Play.
/// The UI-SPEC screens (Library, Game sheet, Basket, Settings) replace it in M4.
struct DevLibraryView: View {
    @Environment(GameStore.self) private var store
    @Environment(LibraryIndex.self) private var index
    @State private var importing = false
    @State private var playing: GameSession?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Built in") {
                    ForEach(Fruit.allCases) { fruit in
                        LabeledContent("No. \(fruit.number)  \(fruit.name)", value: "\(fruit.system) · core \(fruit.coreVersion)")
                    }
                }
                Section("Games · \(store.games.count)") {
                    if store.games.isEmpty {
                        Text("Add .gba or .nes files from Files.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.games) { game in
                        Button {
                            open(game)
                        } label: {
                            LabeledContent(game.title, value: game.fruit.system)
                        }
                        .accessibilityIdentifier("library.game.\(game.title)")
                    }
                }
            }
            .navigationTitle("Fruit Basket")
            .toolbar {
                Button("Add your games") { importing = true }
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: GameStore.importTypes,
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result { store.importFiles(urls) }
            }
            .alert("Can't open this game", isPresented: .constant(failure != nil)) {
                Button("OK") { failure = nil }
            } message: {
                Text(failure ?? "")
            }
        }
        .fullScreenCover(item: $playing) { session in
            PlayScreen(session: session) {
                session.stop()
                playing = nil
            }
        }
    }

    private func open(_ game: Game) {
        do {
            let session = try GameSession(game: game, store: store, index: index)
            session.start()
            playing = session
        } catch let error as CoreError {
            failure = error == .rom ? "The file isn't a \(game.fruit.system) game this core can run." : "\(error)"
        } catch {
            failure = error.localizedDescription
        }
    }
}

extension GameSession: Identifiable {
    var id: URL { game.url }
}
