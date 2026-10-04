import SwiftUI

@main
struct FruitBasketApp: App {
    @State private var store = GameStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            DevLibraryView()
                .environment(store)
                .fruitBasketAppearance()
        }
        .onChange(of: scenePhase) { _, phase in
            // Files dropped in through the Files app show up when the app comes back.
            if phase == .active { store.rescan() }
        }
    }
}
