import Foundation
import Compression

/// Минимальный читалок zip (store/deflate) на Compression.
/// Нужен только для .saga: внутри zip лежат .xpub-файлы.
struct ZipReader {
    struct Entry {
        let name: String
        let method: UInt16
        let compressedSize: Int
        let localHeaderOffset: Int
    }

    private let data: [UInt8]
    private let entries: [Entry]

    init(_ data: Data) throws {
        self.data = [UInt8](data)
        guard let eocd = Self.findEOCD(self.data) else {
            throw SagaDizeError.notAGalchatSaga
        }
        entries = try Self.readCentralDirectory(self.data, eocd: eocd)
    }

    func names() -> [String] { entries.map { $0.name } }

    func read(_ name: String) throws -> Data {
        guard let e = entries.first(where: { $0.name == name }) else {
            throw SagaDizeError.corruptData("zip: нет файла \(name)")
        }
        var off = e.localHeaderOffset
        guard off + 30 <= data.count else { throw SagaDizeError.corruptData("local header") }
        let fnLen = Int(data[off + 26]) | Int(data[off + 27]) << 8
        let exLen = Int(data[off + 28]) | Int(data[off + 29]) << 8
        off += 30 + fnLen + exLen
        guard off + e.compressedSize <= data.count else {
            throw SagaDizeError.corruptData("данные сжатого блока")
        }
        let payload = Array(data[off..<(off + e.compressedSize)])
        switch e.method {
        case 0:
            return Data(payload)
        case 8:
            return try Self.inflateRawDeflate(payload)
        default:
            throw SagaDizeError.unsupportedCompression(Int(e.method))
        }
    }

    // MARK: - Внутреннее

    private static func findEOCD(_ d: [UInt8]) -> Int? {
        let minOff = max(0, d.count - 65_557 - 4)
        var i = d.count - 4
        while i >= minOff {
            if d[i] == 0x50 && d[i+1] == 0x4b && d[i+2] == 0x05 && d[i+3] == 0x06 { return i }
            i -= 1
        }
        return nil
    }

    private static func readCentralDirectory(_ d: [UInt8], eocd: Int) throws -> [Entry] {
        guard eocd + 22 <= d.count else { throw SagaDizeError.corruptData("EOCD") }
        let total = Int(d[eocd + 10]) | Int(d[eocd + 11]) << 8
        // offset CD хранится в 4 байтах (не 2!): у больших zip >64КБ без этого парсер ломается
        var off = Int(d[eocd + 16]) | Int(d[eocd + 17]) << 8
                | Int(d[eocd + 18]) << 16 | Int(d[eocd + 19]) << 24
        var result: [Entry] = []
        result.reserveCapacity(total)
        for _ in 0..<total {
            guard off + 46 <= d.count,
                  d[off] == 0x50 && d[off+1] == 0x4b && d[off+2] == 0x01 && d[off+3] == 0x02
            else { throw SagaDizeError.corruptData("central header") }
            let method = UInt16(d[off + 10]) | UInt16(d[off + 11]) << 8
            let compSize = Int(d[off + 20]) | Int(d[off + 21]) << 8
                       | Int(d[off + 22]) << 16 | Int(d[off + 23]) << 24
            let fnLen = Int(d[off + 28]) | Int(d[off + 29]) << 8
            let exLen = Int(d[off + 30]) | Int(d[off + 31]) << 8
            let cmLen = Int(d[off + 32]) | Int(d[off + 33]) << 8
            let localOff = Int(d[off + 42]) | Int(d[off + 43]) << 8
                       | Int(d[off + 44]) << 16 | Int(d[off + 45]) << 24
            let name = String(decoding: Array(d[(off + 46)..<(off + 46 + fnLen)]), as: UTF8.self)
            result.append(Entry(name: name, method: method, compressedSize: compSize, localHeaderOffset: localOff))
            off += 46 + fnLen + exLen + cmLen
        }
        return result
    }

    /// Raw-deflate из zip: добавляем 2 байта zlib-заголовка и срезаем их из выхода.
    static func inflateRawDeflate(_ payload: [UInt8]) throws -> Data {
        try zlibDecode(payload, header: [0x78, 0x9C])
    }

    /// Нормальный zlib-поток (как в .dize).
    static func inflateZlib(_ payload: Data) throws -> Data {
        try zlibDecode([UInt8](payload))
    }

    private static func zlibDecode(_ payload: [UInt8], header: [UInt8] = []) throws -> Data {
        var input = Data()
        input.reserveCapacity(header.count + payload.count)
        input.append(contentsOf: header)
        input.append(contentsOf: payload)

        var out = Data()
        var capacity = max(1024, input.count * 8)
        while true {
            var output = [UInt8](repeating: 0, count: capacity)
            // compression_decode_buffer returns Int: bytes written, 0 on failure.
            let written = input.withUnsafeBytes { rawIn -> Int in
                output.withUnsafeMutableBytes { rawOut -> Int in
                    compression_decode_buffer(
                        rawOut.baseAddress!.assumingMemoryBound(to: UInt8.self),
                        capacity,
                        rawIn.baseAddress!.assumingMemoryBound(to: UInt8.self) + header.count,
                        input.count - header.count,
                        nil,
                        COMPRESSION_ZLIB
                    )
                }
            }
            if written > 0 {
                out.append(contentsOf: output.prefix(written))
                return out
            } else {
                // Either buffer too small or decode error — grow and retry
                capacity *= 2
                if capacity > 1 << 30 { throw SagaDizeError.corruptData("zlib: слишком большой выход") }
            }
        }
    }
}
