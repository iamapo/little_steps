import Compression
import Foundation

/// Minimal ZIP reader (stored + deflate, incl. ZIP64) for importing backups. iOS has no public unzip API.
struct ZipReader {
    struct Entry {
        let path: String
        fileprivate let archive: Data
        fileprivate let method: UInt16
        fileprivate let compressedSize: Int
        fileprivate let uncompressedSize: Int
        fileprivate let localHeaderOffset: Int

        func data() throws -> Data {
            let header = localHeaderOffset
            guard archive.uint32(at: header) == 0x0403_4B50 else {
                throw ZipError.corrupt
            }
            let nameLength = Int(archive.uint16(at: header + 26))
            let extraLength = Int(archive.uint16(at: header + 28))
            let start = header + 30 + nameLength + extraLength
            guard start + compressedSize <= archive.count else {
                throw ZipError.corrupt
            }
            let compressed = archive.subdata(in: start..<(start + compressedSize))
            switch method {
            case 0:
                return compressed
            case 8:
                return try inflate(compressed, expectedSize: uncompressedSize)
            default:
                throw ZipError.unsupported
            }
        }
    }

    enum ZipError: LocalizedError {
        case corrupt
        case unsupported

        var errorDescription: String? {
            String(localized: "Die ZIP-Datei ist beschädigt oder wird nicht unterstützt.")
        }
    }

    private let archive: Data

    init(url: URL) throws {
        archive = try Data(contentsOf: url, options: .alwaysMapped)
    }

    init(data: Data) {
        archive = data
    }

    func entries() throws -> [Entry] {
        let eocd = try findEndOfCentralDirectory()
        var count = Int(archive.uint16(at: eocd + 10))
        var offset = Int(archive.uint32(at: eocd + 16))
        // ZIP64: the real values live in the ZIP64 end record, found via the locator right before the EOCD.
        if count == 0xFFFF || offset == 0xFFFF_FFFF, eocd >= 20, archive.uint32(at: eocd - 20) == 0x0706_4B50 {
            let zip64 = Int(archive.uint64(at: eocd - 20 + 8))
            guard zip64 + 56 <= archive.count, archive.uint32(at: zip64) == 0x0606_4B50 else {
                throw ZipError.corrupt
            }
            count = Int(archive.uint64(at: zip64 + 32))
            offset = Int(archive.uint64(at: zip64 + 48))
        }

        var entries: [Entry] = []
        for _ in 0..<count {
            guard offset + 46 <= archive.count, archive.uint32(at: offset) == 0x0201_4B50 else {
                throw ZipError.corrupt
            }
            let method = archive.uint16(at: offset + 10)
            var compressedSize = Int(archive.uint32(at: offset + 20))
            var uncompressedSize = Int(archive.uint32(at: offset + 24))
            let nameLength = Int(archive.uint16(at: offset + 28))
            let extraLength = Int(archive.uint16(at: offset + 30))
            let commentLength = Int(archive.uint16(at: offset + 32))
            var localHeaderOffset = Int(archive.uint32(at: offset + 42))
            let nameStart = offset + 46
            guard nameStart + nameLength + extraLength <= archive.count else {
                throw ZipError.corrupt
            }
            let name = String(decoding: archive.subdata(in: nameStart..<(nameStart + nameLength)), as: UTF8.self)

            // ZIP64 extra field (0x0001) holds only the values that overflowed, in this order.
            var extra = nameStart + nameLength
            let extraEnd = extra + extraLength
            while extra + 4 <= extraEnd {
                let id = archive.uint16(at: extra)
                let size = Int(archive.uint16(at: extra + 2))
                if id == 0x0001 {
                    var field = extra + 4
                    if uncompressedSize == 0xFFFF_FFFF {
                        uncompressedSize = Int(archive.uint64(at: field))
                        field += 8
                    }
                    if compressedSize == 0xFFFF_FFFF {
                        compressedSize = Int(archive.uint64(at: field))
                        field += 8
                    }
                    if localHeaderOffset == 0xFFFF_FFFF {
                        localHeaderOffset = Int(archive.uint64(at: field))
                    }
                }
                extra += 4 + size
            }

            if !name.hasSuffix("/") {
                entries.append(Entry(
                    path: name,
                    archive: archive,
                    method: method,
                    compressedSize: compressedSize,
                    uncompressedSize: uncompressedSize,
                    localHeaderOffset: localHeaderOffset
                ))
            }
            offset = extraEnd + commentLength
        }
        return entries
    }

    private func findEndOfCentralDirectory() throws -> Int {
        guard archive.count >= 22 else {
            throw ZipError.corrupt
        }
        // The EOCD is at the end, followed by an optional comment of up to 64 KB.
        let lowest = max(0, archive.count - 22 - 0xFFFF)
        var position = archive.count - 22
        while position >= lowest {
            if archive.uint32(at: position) == 0x0605_4B50 {
                return position
            }
            position -= 1
        }
        throw ZipError.corrupt
    }
}

private func inflate(_ data: Data, expectedSize: Int) throws -> Data {
    if expectedSize == 0 {
        return Data()
    }
    var output = Data(count: expectedSize)
    let written = output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) -> Int in
        data.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
            guard let destinationBase = destination.bindMemory(to: UInt8.self).baseAddress,
                  let sourceBase = source.bindMemory(to: UInt8.self).baseAddress
            else {
                return 0
            }
            // COMPRESSION_ZLIB is raw DEFLATE (RFC 1951), exactly what ZIP uses.
            return compression_decode_buffer(destinationBase, expectedSize, sourceBase, data.count, nil, COMPRESSION_ZLIB)
        }
    }
    guard written == expectedSize else {
        throw ZipReader.ZipError.corrupt
    }
    return output
}

private extension Data {
    func uint16(at offset: Int) -> UInt16 {
        guard offset + 2 <= count else { return 0 }
        return withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self) }.littleEndian
    }

    func uint32(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        return withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }.littleEndian
    }

    func uint64(at offset: Int) -> UInt64 {
        guard offset + 8 <= count else { return 0 }
        return withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt64.self) }.littleEndian
    }
}
