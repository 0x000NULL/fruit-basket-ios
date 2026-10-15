import SwiftUI
import UIKit

/// Settings (UI-SPEC 3.6).
struct SettingsView: View {
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .system
    @AppStorage(GameSession.DefaultsKey.scaleMode) private var scaleMode: ScaleMode = .integer
    @AppStorage("controlHaptics") private var haptics = true
    @AppStorage("controlOpacity") private var opacity = 1.0
    @AppStorage("hideControlsWithController") private var hideWithController = true
    @AppStorage(GameSession.DefaultsKey.turboA) private var turboA = true
    @AppStorage(GameSession.DefaultsKey.turboB) private var turboB = false
    @AppStorage(FrameQueuePrefs.key) private var frameQueue = true
    @AppStorage(DMGPalette.defaultKey) private var dmgPalette: DMGPalette = .peaSoup
    @AppStorage(PixelAspect.defaultsKey) private var snesAspect: PixelAspect = .square
    @Environment(GameStore.self) private var store
    @State private var showingFilesHelp = false

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppearancePreference.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.appearance")
            }

            Section("Play") {
                Picker("Screen", selection: $scaleMode) {
                    Text("Integer").tag(ScaleMode.integer)
                    Text("Fill").tag(ScaleMode.fill)
                }
                Toggle("Haptics on touch controls", isOn: $haptics)
                LabeledContent("Touch-control opacity") {
                    Slider(value: $opacity, in: 0.3...1)
                        .frame(maxWidth: 160)
                }
                Toggle("Turbo A on (Crabapple)", isOn: $turboA)
                Toggle("Turbo B on (Crabapple)", isOn: $turboB)
            }

            Section {
                LabeledContent("Frame queue") {
                    Picker("Frame queue", selection: $frameQueue) {
                        Text("2").tag(true)
                        Text("Off").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 140)
                    .accessibilityIdentifier("settings.frameQueue")
                }
            } footer: {
                Text("Kumquat and Starfruit run two frames ahead of the screen so heavy scenes don't stutter. Off lowers input lag.")
            }

            Section {
                ForEach(DMGPalette.allCases) { palette in
                    Button { dmgPalette = palette } label: {
                        HStack(spacing: Spacing.s12) {
                            PaletteSwatch(palette: palette).frame(width: 64, height: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(palette.title).typeStyle(TypeScale.buttonM).foregroundStyle(Ink.ink)
                                Text(palette.blurb).typeStyle(TypeScale.dataS).foregroundStyle(Ink.muted)
                            }
                            Spacer()
                            if dmgPalette == palette {
                                Image(systemName: "checkmark").foregroundStyle(Ink.ink)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(dmgPalette == palette ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("settings.palette.\(palette.rawValue)")
                }
            } header: {
                Text("Game Boy palette (Olive)")
            } footer: {
                Text("Four shades for every Game Boy game. Game Boy Color games keep their own colours. A game can have its own palette from Pause.")
            }

            Section {
                Picker("Aspect", selection: $snesAspect) {
                    ForEach(PixelAspect.allCases) { Text($0.settingsTitle).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityIdentifier("settings.aspect")
            } header: {
                Text("Super Nintendo aspect (Mulberry)")
            } footer: {
                Text("8:7 shows every pixel square. 4:3 · TV stretches the picture by 8/7, the shape it had on a television. Pause changes it too.")
            }

            Section("Controllers") {
                Toggle("Hide touch controls when a controller connects", isOn: $hideWithController)
            }

            Section("Storage") {
                Button("Open in Files") { showingFilesHelp = true }
                    .accessibilityIdentifier("settings.openInFiles")
                LabeledContent("Games", value: "\(store.games.count)")
                LabeledContent("Space used", value: spaceUsed())
            }

            Section("About") {
                LabeledContent("Fruit Basket", value: appVersion)
                LabeledContent("Strawberry core", value: Fruit.strawberry.coreVersion)
                LabeledContent("Crabapple core", value: Fruit.crabapple.coreVersion)
                LabeledContent("Olive core", value: Fruit.olive.coreVersion)
                LabeledContent("Mulberry core", value: Fruit.mulberry.coreVersion)
                LabeledContent("Pear core", value: Fruit.pear.coreVersion)
                LabeledContent("Fig core", value: Fruit.fig.coreVersion)
                LabeledContent("Coconut core", value: Fruit.coconut.coreVersion)
                LabeledContent("Kiwi core", value: Fruit.kiwi.coreVersion)
                LabeledContent("Cherry core", value: Fruit.cherry.coreVersion)
                LabeledContent("Durian core", value: Fruit.durian.coreVersion)
                LabeledContent("Plum core", value: Fruit.plum.coreVersion)
                LabeledContent("Kumquat core", value: Fruit.kumquat.coreVersion)
                LabeledContent("Starfruit core", value: Fruit.starfruit.coreVersion)
                NavigationLink("Licences") { LicencesView() }
                    .accessibilityIdentifier("settings.licences")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Ink.bg)
        .navigationTitle("Settings")
        .alert("Fruit Basket in Files", isPresented: $showingFilesHelp) {
            Button("Open Files") {
                if let url = URL(string: "shareddocuments://\(store.documents.path(percentEncoded: true))") {
                    UIApplication.shared.open(url)
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Open the Files app, go to On My iPhone › Fruit Basket. Each fruit has a games folder; drop .gba, .nes, .sfc, .smc, .a26, .pce, .sms, .gg, .md or .neo files there, and Neo Geo zip sets in Durian/games and they appear in the Library. A PS1 game is a folder in Fig/games holding its .cue and .bin files. PSP games (.iso, .cso, .chd, .pbp) go in Kumquat/games, and Kumquat/ms0 is the memory stick, shared by every PSP game. N64 games (.z64, .n64, .v64) go in Starfruit/games; their saves sit beside them as <game id>.sav and .mpk.")
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    private func spaceUsed() -> String {
        let fm = FileManager.default
        guard let walker = fm.enumerator(at: store.documents, includingPropertiesForKeys: [.fileSizeKey]) else { return "—" }
        var bytes = 0
        for case let url as URL in walker {
            bytes += (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

/// Licences: the bundled fonts (OFL 1.1), the cores, and the test-ROM credits.
struct LicencesView: View {
    private struct Item: Identifiable {
        let title: String
        let detail: String
        let file: String?
        var id: String { title }
    }

    private let items = [
        Item(title: "Archivo", detail: "SIL Open Font License 1.1", file: "OFL-Archivo"),
        Item(title: "Source Serif 4", detail: "SIL Open Font License 1.1", file: "OFL-SourceSerif4"),
        Item(title: "IBM Plex Mono", detail: "SIL Open Font License 1.1", file: "OFL-IBMPlexMono"),
        Item(title: "Silkscreen", detail: "SIL Open Font License 1.1", file: "OFL-Silkscreen"),
        Item(title: "Strawberry (GBA core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Crabapple (NES core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Olive (Game Boy core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Mulberry (SNES core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Pear (DS core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Fig (PS1 core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Coconut (2600 core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Kiwi (PC Engine core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Cherry (Master System / Game Gear core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Plum (Genesis core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Durian (Neo Geo core)", detail: "MIT · Ethan Aldrich; its set database comes from MAME's hash/neogeo.xml (CC0)", file: nil),
        Item(title: "Starfruit (N64 core)", detail: "MIT · Ethan Aldrich", file: nil),
        Item(title: "Kumquat (PSP core)", detail: "MIT · Ethan Aldrich; movies through rusty_h264 (BSD-2-Clause), CHD images through chd-rs (BSD-3-Clause)", file: "Licences-Kumquat"),
        Item(title: "Test ROMs (Debug builds only)", detail: "jsmolka/gba-tests (MIT, Julian Smolka) · 100thCoin/AccuracyCoin (MIT, Chris Siebert) · dmg-acid2, cgb-acid2 (MIT, Matt Currie) · undisbeliever INIDISP tests (MIT, Marcus Rowe) · Pear's hello.nds as pear-hello.nds (MIT, Ethan Aldrich; built with BlocksDS, notices in test-roms/nds/NOTICE) · Fig's hello.exe as fig-hello.exe and its test disc (MIT, Ethan Aldrich; built with PSn00bSDK, whose libpsn00b is MPL-2.0, notices in test-roms/ps1/fig-test-disc.NOTICE.txt) · Coconut's hello.a26 as coconut-hello.a26 (MIT, Ethan Aldrich; no third-party code) · Kiwi's hello.pce as kiwi-hello.pce (MIT, Ethan Aldrich; no third-party code) · Cherry's hello.sms as cherry-hello.sms (MIT, Ethan Aldrich; no third-party code) · Durian's test sets durian-hello.neo, durian-hello.zip and durian-helloc.zip (MIT, Ethan Aldrich; no BIOS) · Plum's plum-hello.md (MIT, Ethan Aldrich; no third-party code) · Kumquat's hello.pbp as kumquat-hello.pbp (MIT, Ethan Aldrich; built with pspsdk (BSD), newlib and libgcc, notices in test-roms/psp/kumquat-hello.NOTICE.txt) · Starfruit's hello.z64 as starfruit-hello.z64 (MIT, Ethan Aldrich; built with libdragon, released under the Unlicense)", file: nil),
    ]

    var body: some View {
        List(items) { item in
            if let file = item.file, let url = Bundle.main.url(forResource: file, withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                NavigationLink {
                    ScrollView { Text(text).font(.system(.footnote, design: .monospaced)).padding() }
                        .navigationTitle(item.title)
                } label: {
                    LabeledContent(item.title, value: item.detail)
                }
            } else {
                LabeledContent(item.title, value: item.detail)
            }
        }
        .navigationTitle("Licences")
    }
}
