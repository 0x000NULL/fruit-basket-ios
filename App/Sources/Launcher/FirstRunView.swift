import SwiftUI

/// First run (UI-SPEC 3.4): shown in the Library when there are no games.
struct FirstRunView: View {
    @Binding var path: [LibraryRoute]
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s24) {
                HStack(spacing: Spacing.s10) {
                    ForEach(0..<3, id: \.self) { _ in
                        Rectangle()
                            .strokeBorder(Ink.rule, style: StrokeStyle(lineWidth: Border.strong, dash: [6, 4]))
                            .frame(height: 120)
                    }
                }
                .accessibilityHidden(true)

                Text("Add your games")
                    .typeStyle(TypeScale.heroL)
                    .foregroundStyle(Ink.ink)
                Text("Pick Game Boy Advance or NES games from Files. They're copied into Fruit Basket and show up here on their own.")
                    .typeStyle(TypeScale.body)
                    .foregroundStyle(Ink.muted)
                    .frame(maxWidth: 420, alignment: .leading)

                Button("Add your games") { importing = true }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("firstRun.add")

                VStack(alignment: .leading, spacing: 0) {
                    Text("Built in · \(Fruit.allCases.count)")
                        .typeStyle(TypeScale.section)
                        .foregroundStyle(Ink.ink)
                        .padding(.bottom, Spacing.s8)
                    ForEach(Fruit.allCases) { fruit in
                        Button { path.append(.fruit(fruit)) } label: {
                            HStack(spacing: Spacing.s12) {
                                Image(fruit.spriteAsset).interpolation(.none).resizable().frame(width: 32, height: 32)
                                Text(fruit.name).typeStyle(TypeScale.nameS).foregroundStyle(Ink.ink)
                                Text("\(fruit.consoles) · .\(fruit.romExtensions.joined(separator: ", ."))")
                                    .typeStyle(TypeScale.dataS).foregroundStyle(Ink.muted)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Ink.muted)
                            }
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("firstRun.fruit.\(fruit.rawValue)")
                        Rectangle().fill(Ink.rule).frame(height: Border.hairline)
                    }
                }
            }
            .padding(Spacing.s16)
        }
        .gameImporter(isPresented: $importing)
    }
}

extension View {
    /// The Files importer for .gba / .nes / .zip (UI-SPEC 6), with a result toast.
    func gameImporter(isPresented: Binding<Bool>) -> some View {
        modifier(GameImporter(isPresented: isPresented))
    }
}

private struct GameImporter: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(GameStore.self) private var store
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: GameStore.importTypes, allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                let outcome = store.importFiles(urls)
                switch (outcome.imported.count, outcome.skipped.count) {
                case (0, _): message = "No GBA or NES games in what you picked."
                case (let n, 0): message = n == 1 ? "Added \(outcome.imported[0])." : "Added \(n) games."
                case (let n, let s): message = "Added \(n), skipped \(s) that weren't games."
                }
            }
            .overlay(alignment: .bottom) {
                if let message {
                    Toast(title: message)
                        .padding(Spacing.s16)
                        .task(id: message) {
                            try? await Task.sleep(for: .seconds(3))
                            if self.message == message { self.message = nil }
                        }
                }
            }
    }
}
