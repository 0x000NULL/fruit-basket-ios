import Foundation

/// Launch arguments for the UI-test screenshot tour (and manual testing). Both are no-ops unless
/// passed, and seeding only works in Debug builds, which bundle the free test ROMs.
///
///     -fb-reset              wipe Documents (games, saves, states) and UserDefaults
///     -fb-seed-test-roms     copy hello.gba, AccuracyCoin.nes, dmg-acid2.gb, cgb-acid2.gbc,
///                            hdma-2100-glitch-2ch-0a.sfc and pear-hello.nds
///                            into Documents/<Fruit>/games
///     -fb-ignore-controllers don't watch game controllers, so touch controls always show (the
///                            simulator presents the Mac keyboard as a controller, which would
///                            hide them in every screenshot)
enum LaunchArguments {
    static let reset = "-fb-reset"
    static let seedTestROMs = "-fb-seed-test-roms"
    static let ignoreControllersFlag = "-fb-ignore-controllers"

    static var ignoreControllers: Bool {
        ProcessInfo.processInfo.arguments.contains(ignoreControllersFlag)
    }

    /// Runs before the first GameStore is created.
    static func apply(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        let fm = FileManager.default
        let documents = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]

        if arguments.contains(reset) {
            for url in (try? fm.contentsOfDirectory(at: documents, includingPropertiesForKeys: nil)) ?? [] {
                try? fm.removeItem(at: url)
            }
            if let domain = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
        }

        if arguments.contains(seedTestROMs) {
            // Debug builds copy test-roms/ into the app as TestROMs/ (project.yml build script).
            guard let bundled = Bundle.main.url(forResource: "TestROMs", withExtension: nil) else { return }
            let seeds: [(file: String, fruit: Fruit)] = [
                ("hello.gba", .strawberry), ("AccuracyCoin.nes", .crabapple),
                ("dmg-acid2.gb", .olive), ("cgb-acid2.gbc", .olive),
                ("hdma-2100-glitch-2ch-0a.sfc", .mulberry), ("pear-hello.nds", .pear),
                // A PS1 disc game is a folder (UI-SPEC §14); copyItem copies it whole.
                ("fig-hello.exe", .fig), ("fig-test-disc", .fig),
                ("coconut-hello.a26", .coconut), ("kiwi-hello.pce", .kiwi),
                ("cherry-hello.sms", .cherry),
                // A Neo Geo set stays a zip (UI-SPEC §18).
                ("durian-hello.zip", .durian), ("plum-hello.md", .plum),
                ("kumquat-hello.pbp", .kumquat), ("starfruit-hello.z64", .starfruit),
            ]
            for seed in seeds {
                let folder = documents.appending(path: seed.fruit.name).appending(path: "games")
                try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
                let dest = folder.appending(path: seed.file)
                if !fm.fileExists(atPath: dest.path(percentEncoded: false)) {
                    try? fm.copyItem(at: bundled.appending(path: seed.file), to: dest)
                }
            }
        }
    }
}
