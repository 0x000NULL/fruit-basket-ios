import CryptoKit
import Foundation
import UIKit

/// What a filled state slot shows in Pause.
struct SlotInfo: Equatable {
    let slot: Int
    let savedAt: Date
    let thumbnail: UIImage?
}

/// Save states for one game (UI-SPEC 6):
///
///     Documents/States/<Fruit>/<rom-sha1>/slot1...4.state + .png, auto.state
///
/// Keyed by the ROM's SHA-1 so renaming or re-importing a game keeps its states. State files are
/// zlib-compressed behind a small header (GBA states are ~429 KB raw). Saving over a slot keeps
/// the old files as `.prev` until `commit`, so the Saved toast's Undo can restore them.
final class StateStore: @unchecked Sendable {
    static let slotCount = 4
    let folder: URL
    private let fm = FileManager.default

    init(documents: URL, fruit: Fruit, romSHA1: String) {
        folder = Self.folder(documents: documents, fruit: fruit, romSHA1: romSHA1)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    static func folder(documents: URL, fruit: Fruit, romSHA1: String) -> URL {
        documents.appending(path: "States", directoryHint: .isDirectory)
            .appending(path: fruit.name, directoryHint: .isDirectory)
            .appending(path: romSHA1, directoryHint: .isDirectory)
    }

    static func sha1Hex(_ data: Data) -> String {
        Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func stateURL(slot: Int) -> URL { folder.appending(path: "slot\(slot).state") }
    func thumbnailURL(slot: Int) -> URL { folder.appending(path: "slot\(slot).png") }
    var autoURL: URL { folder.appending(path: "auto.state") }
    private func previous(_ url: URL) -> URL { url.appendingPathExtension("prev") }

    // MARK: Slots

    func info(slot: Int) -> SlotInfo? {
        let url = stateURL(slot: slot)
        guard let attrs = try? fm.attributesOfItem(atPath: url.path(percentEncoded: false)),
              let date = attrs[.modificationDate] as? Date
        else { return nil }
        let thumb = (try? Data(contentsOf: thumbnailURL(slot: slot))).flatMap(UIImage.init(data:))
        return SlotInfo(slot: slot, savedAt: date, thumbnail: thumb)
    }

    func allInfo() -> [SlotInfo?] {
        (1...Self.slotCount).map { info(slot: $0) }
    }

    /// Writes a slot. An existing slot is kept aside as `.prev` (for Undo) until `commit`.
    /// Returns the replaced slot's info, if there was one.
    @discardableResult
    func write(state: Data, thumbnailPNG: Data?, slot: Int) throws -> SlotInfo? {
        let replaced = info(slot: slot)
        for url in [stateURL(slot: slot), thumbnailURL(slot: slot)] {
            try? fm.removeItem(at: previous(url))
            if fm.fileExists(atPath: url.path(percentEncoded: false)) {
                try fm.moveItem(at: url, to: previous(url))
            }
        }
        try Self.compress(state).write(to: stateURL(slot: slot), options: .atomic)
        if let thumbnailPNG {
            try thumbnailPNG.write(to: thumbnailURL(slot: slot), options: .atomic)
        }
        return replaced
    }

    /// Undo the last `write` to `slot`: put the previous files back (or clear the slot if it
    /// was empty before).
    func undo(slot: Int) {
        for url in [stateURL(slot: slot), thumbnailURL(slot: slot)] {
            try? fm.removeItem(at: url)
            if fm.fileExists(atPath: previous(url).path(percentEncoded: false)) {
                try? fm.moveItem(at: previous(url), to: url)
            }
        }
    }

    /// The toast went away without Undo: drop the kept copy.
    func commit(slot: Int) {
        for url in [stateURL(slot: slot), thumbnailURL(slot: slot)] {
            try? fm.removeItem(at: previous(url))
        }
    }

    func read(slot: Int) throws -> Data {
        try Self.decompress(Data(contentsOf: stateURL(slot: slot)))
    }

    func delete(slot: Int) {
        for url in [stateURL(slot: slot), thumbnailURL(slot: slot)] {
            try? fm.removeItem(at: url)
            try? fm.removeItem(at: previous(url))
        }
    }

    // MARK: auto.state

    func writeAuto(_ state: Data) throws {
        try Self.compress(state).write(to: autoURL, options: .atomic)
    }

    func readAuto() -> Data? {
        (try? Data(contentsOf: autoURL)).flatMap { try? Self.decompress($0) }
    }

    func deleteAuto() {
        try? fm.removeItem(at: autoURL)
    }

    // MARK: Compression

    private static let magic = Data("FBZ1".utf8)

    enum FileError: Error { case notAStateFile }

    /// "FBZ1" + raw length (UInt32 LE) + zlib.
    static func compress(_ raw: Data) throws -> Data {
        let packed = try (raw as NSData).compressed(using: .zlib) as Data
        var length = UInt32(raw.count).littleEndian
        return magic + Data(bytes: &length, count: 4) + packed
    }

    static func decompress(_ file: Data) throws -> Data {
        guard file.count >= 8, file.prefix(4) == magic else { throw FileError.notAStateFile }
        let length = file.subdata(in: 4..<8).withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
        let raw = try (file.subdata(in: 8..<file.count) as NSData).decompressed(using: .zlib) as Data
        guard raw.count == Int(length) else { throw FileError.notAStateFile }
        return raw
    }
}

enum Thumbnail {
    /// PNG of an RGBA8888 picture (A = 255), for slot tiles and the Saved toast.
    static func png(rgba: Data, width: Int, height: Int) -> Data? {
        image(rgba: rgba, width: width, height: height)?.pngData()
    }

    /// Like `png(rgba:width:height:)`, resampled (nearest neighbour) to `size` when it differs.
    static func png(rgba: Data, width: Int, height: Int, scaledTo size: (width: Int, height: Int)) -> Data? {
        guard let image = image(rgba: rgba, width: width, height: height) else { return nil }
        guard size.width != width || size.height != height, let cg = image.cgImage else { return image.pngData() }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size.width, height: size.height), format: format)
        return renderer.pngData { context in
            context.cgContext.interpolationQuality = .none
            context.cgContext.translateBy(x: 0, y: CGFloat(size.height))
            context.cgContext.scaleBy(x: 1, y: -1)
            context.cgContext.draw(cg, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        }
    }

    static func image(rgba: Data, width: Int, height: Int) -> UIImage? {
        guard rgba.count >= width * height * 4,
              let provider = CGDataProvider(data: rgba as CFData),
              let cg = CGImage(
                  width: width, height: height,
                  bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              )
        else { return nil }
        return UIImage(cgImage: cg)
    }
}
