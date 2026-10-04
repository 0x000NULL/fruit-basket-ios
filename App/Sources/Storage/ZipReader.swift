import Foundation

/// A minimal .zip reader for ROM imports (UI-SPEC 6: "a zip is unpacked app-side"; the cores take
/// raw bytes). Reads the central directory and extracts stored (0) and deflated (8) entries,
/// checking each CRC-32. No ZIP64, no encryption: neither shows up in ROM archives, and both are
/// refused cleanly.
struct ZipReader {
    struct Entry: Equatable {
        let name: String
        let method: UInt16
        let compressedSize: Int
        let size: Int
        let crc32: UInt32
        fileprivate let localHeaderOffset: Int

        var isDirectory: Bool { name.hasSuffix("/") }
        /// The last path component ("Game (USA).gba").
        var fileName: String { (name as NSString).lastPathComponent }
    }

    enum ZipError: Error, Equatable {
        case notAZip
        case unsupported(String)
        case corrupt(String)
        case tooLarge
    }

    /// Refuses entries larger than this when uncompressed (GBA ROMs top out at 32 MiB).
    static let maxEntrySize = 64 * 1024 * 1024

    let entries: [Entry]
    private let data: Data

    init(data: Data) throws {
        self.data = data
        entries = try Self.readDirectory(data)
    }

    func extract(_ entry: Entry) throws -> Data {
        guard entry.size <= Self.maxEntrySize else { throw ZipError.tooLarge }
        let lh = entry.localHeaderOffset
        guard data.u32(at: lh) == 0x0403_4B50 else { throw ZipError.corrupt("local header") }
        let start = lh + 30 + Int(data.u16(at: lh + 26)) + Int(data.u16(at: lh + 28))
        guard start >= 0, start + entry.compressedSize <= data.count else { throw ZipError.corrupt("entry bounds") }
        let packed = data.subdata(in: (data.startIndex + start)..<(data.startIndex + start + entry.compressedSize))

        let raw: Data
        switch entry.method {
        case 0:
            raw = packed
        case 8:
            // Apple's .zlib is raw DEFLATE (RFC 1951), which is exactly what zip stores.
            raw = try (packed as NSData).decompressed(using: .zlib) as Data
        default:
            throw ZipError.unsupported("compression method \(entry.method)")
        }
        guard raw.count == entry.size else { throw ZipError.corrupt("size") }
        guard CRC32.checksum(raw) == entry.crc32 else { throw ZipError.corrupt("CRC") }
        return raw
    }

    // MARK: Central directory

    private static func readDirectory(_ d: Data) throws -> [Entry] {
        // End of central directory: 22 bytes plus up to 64 KiB of comment, at the end.
        guard d.count >= 22 else { throw ZipError.notAZip }
        let lowest = max(0, d.count - 22 - 0xFFFF)
        var eocd = -1
        var i = d.count - 22
        while i >= lowest {
            if d.u32(at: i) == 0x0605_4B50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.notAZip }

        let count = Int(d.u16(at: eocd + 10))
        let cdSize = Int(d.u32(at: eocd + 12))
        let cdOffset = Int(d.u32(at: eocd + 16))
        if count == 0xFFFF || d.u32(at: eocd + 16) == 0xFFFF_FFFF { throw ZipError.unsupported("ZIP64") }
        guard cdOffset + cdSize <= d.count else { throw ZipError.corrupt("central directory bounds") }

        var entries: [Entry] = []
        var p = cdOffset
        for _ in 0..<count {
            guard p + 46 <= d.count, d.u32(at: p) == 0x0201_4B50 else { throw ZipError.corrupt("central header") }
            let flags = d.u16(at: p + 8)
            let nameLength = Int(d.u16(at: p + 28))
            let extraLength = Int(d.u16(at: p + 30))
            let commentLength = Int(d.u16(at: p + 32))
            guard p + 46 + nameLength <= d.count else { throw ZipError.corrupt("name bounds") }
            let nameBytes = d.subdata(in: (d.startIndex + p + 46)..<(d.startIndex + p + 46 + nameLength))
            // Bit 11: UTF-8 names. Otherwise CP437; Latin-1 is close enough for ROM names.
            let name = String(data: nameBytes, encoding: flags & 0x0800 != 0 ? .utf8 : .isoLatin1) ?? ""
            if flags & 0x0001 != 0 { throw ZipError.unsupported("encrypted entry \(name)") }
            entries.append(Entry(
                name: name,
                method: d.u16(at: p + 10),
                compressedSize: Int(d.u32(at: p + 20)),
                size: Int(d.u32(at: p + 24)),
                crc32: d.u32(at: p + 16),
                localHeaderOffset: Int(d.u32(at: p + 42))
            ))
            p += 46 + nameLength + extraLength + commentLength
        }
        return entries
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { raw in
            for byte in raw.bindMemory(to: UInt8.self) {
                crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

private extension Data {
    func u16(at offset: Int) -> UInt16 {
        guard offset >= 0, offset + 2 <= count else { return 0 }
        let i = startIndex + offset
        return UInt16(self[i]) | UInt16(self[i + 1]) << 8
    }

    func u32(at offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= count else { return 0 }
        let i = startIndex + offset
        return UInt32(self[i]) | UInt32(self[i + 1]) << 8 | UInt32(self[i + 2]) << 16 | UInt32(self[i + 3]) << 24
    }
}
