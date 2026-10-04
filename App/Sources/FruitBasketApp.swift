import SwiftUI

@main
struct FruitBasketApp: App {
    @State private var store: GameStore
    @State private var index: LibraryIndex
    @State private var launcher: GameLauncher
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // -fb-reset / -fb-seed-test-roms (UI tests) must run before the store scans Documents.
        LaunchArguments.apply()
        let store = GameStore()
        let index = LibraryIndex()
        _store = State(initialValue: store)
        _index = State(initialValue: index)
        _launcher = State(initialValue: GameLauncher(store: store, index: index))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(index)
                .environment(launcher)
                .fruitBasketAppearance()
        }
        .onChange(of: scenePhase) { _, phase in
            // Files dropped in through the Files app show up when the app comes back.
            if phase == .active { store.rescan() }
        }
    }
}
