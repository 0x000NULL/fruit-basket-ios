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

/// Licences: every entry of the generated `notices.json` (the cores, the Rust standard library,
/// each linked crate, compiled-in data, the fonts), one section per kind, each opening its full
/// licence and NOTICE texts; then the Debug-only test-ROM credits.
struct LicencesView: View {
    private let notices = Notices.bundled()

    private static let testROMs = "jsmolka/gba-tests (MIT, Julian Smolka) · 100thCoin/AccuracyCoin (MIT, Chris Siebert) · dmg-acid2, cgb-acid2 (MIT, Matt Currie) · undisbeliever INIDISP tests (MIT, Marcus Rowe) · Pear's hello.nds as pear-hello.nds (MIT, Ethan Aldrich; built with BlocksDS, notices in test-roms/nds/NOTICE) · Fig's hello.exe as fig-hello.exe and its test disc (MIT, Ethan Aldrich; built with PSn00bSDK, whose libpsn00b is MPL-2.0, notices in test-roms/ps1/fig-test-disc.NOTICE.txt) · Coconut's hello.a26 as coconut-hello.a26 (MIT, Ethan Aldrich; no third-party code) · Kiwi's hello.pce as kiwi-hello.pce (MIT, Ethan Aldrich; no third-party code) · Cherry's hello.sms as cherry-hello.sms (MIT, Ethan Aldrich; no third-party code) · Durian's test sets durian-hello.neo, durian-hello.zip and durian-helloc.zip (MIT, Ethan Aldrich; no BIOS) · Plum's plum-hello.md (MIT, Ethan Aldrich; no third-party code) · Kumquat's hello.pbp as kumquat-hello.pbp (MIT, Ethan Aldrich; built with pspsdk (BSD), newlib and libgcc, notices in test-roms/psp/kumquat-hello.NOTICE.txt) · Starfruit's hello.z64 as starfruit-hello.z64 (MIT, Ethan Aldrich; built with libdragon, released under the Unlicense)"

    var body: some View {
        List {
            if let notices {
                ForEach(Notices.Kind.allCases, id: \.self) { kind in
                    let entries = notices.entries(kind)
                    if !entries.isEmpty {
                        Section(kind.title) {
                            ForEach(entries) { entry in
                                NavigationLink {
                                    NoticeView(entry: entry, facts: notices.facts(entry),
                                               texts: notices.licenceTexts(entry), notices: notices.noticeTexts(entry))
                                } label: {
                                    LabeledContent(entry.name, value: entry.chosen)
                                }
                                .accessibilityIdentifier("licences.\(entry.kind.rawValue).\(entry.name)")
                            }
                        }
                    }
                }
            } else {
                Text("The licence notices are missing from this build.")
            }
            #if DEBUG
            Section("Test ROMs (Debug builds only)") {
                Text(Self.testROMs).font(.footnote)
            }
            #endif
        }
        .navigationTitle("Licences")
        .accessibilityIdentifier("licences.list")
    }
}

/// One notice: its facts (version, licence, who uses it), copyright, credit, then each licence
/// text in full and each NOTICE under a "Notice" eyebrow.
private struct NoticeView: View {
    let entry: Notices.Entry
    let facts: [String]
    let texts: [String]
    let notices: [String]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(facts, id: \.self) { Text($0).font(.subheadline) }
                ForEach(entry.copyright, id: \.self) { Text($0).font(.footnote) }
                if let credit = entry.credit { Text(credit).font(.footnote) }
                ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                    Divider()
                    Text(text).font(.system(.footnote, design: .monospaced))
                }
                ForEach(Array(notices.enumerated()), id: \.offset) { _, text in
                    Divider()
                    Text("Notice").typeStyle(TypeScale.eyebrow).foregroundStyle(Ink.muted)
                    Text(text).font(.system(.footnote, design: .monospaced))
                }
            }
            .padding()
            .accessibilityIdentifier("licences.notice")
        }
        .navigationTitle(entry.name)
    }
}
