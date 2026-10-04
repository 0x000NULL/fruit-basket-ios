import SwiftUI

@main
struct FruitBasketApp: App {
    @State private var store: GameStore
    @State private var index: LibraryIndex
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // -fb-reset / -fb-seed-test-roms (UI tests) must run before the store scans Documents.
        LaunchArguments.apply()
        _store = State(initialValue: GameStore())
        _index = State(initialValue: LibraryIndex())
    }

    var body: some Scene {
        WindowGroup {
            DevLibraryView()
                .environment(store)
                .environment(index)
                .fruitBasketAppearance()
        }
        .onChange(of: scenePhase) { _, phase in
            // Files dropped in through the Files app show up when the app comes back.
            if phase == .active { store.rescan() }
        }
    }
}
