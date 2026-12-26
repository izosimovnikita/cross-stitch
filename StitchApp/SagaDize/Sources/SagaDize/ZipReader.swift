import Foundation
import Compression

/// Минимальный читалок zip (store/deflate) на Compression.
/// Нужен только для .saga: внутри zip лежат .xpub-файлы.
///
/// ВАЖНО: кодек Apple `COMPRESSION_ZLIB` — это *сырой* DEFLATE (RFC 1951),
/// а не zlib-контейнер (RFC 1950). Это прямо указано в документации Apple
/// (эквивалент `deflateInit2(..., -15, ...)`: windowBits = -15, без заголовка).
/// Поэтому для полного zlib-потока (формат .dize) мы сами снимаем заголовок
/// и хвост Adler-32, декодируем «сердцевину» и *проверяем* контрольную сумму —
/// тогда ложь декодера становится громкой ошибкой, а не тихой порчей данных.
struct ZipReader {
    struct Entry {
        let name: String
        let method: UInt16
        let crc32: UInt32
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
        // Публичные API ZipReader отдают Data (как inflateZlib и read) —
        // конвертация в [UInt8] живёт здесь, в единственном месте.
        let result: Data
        switch e.method {
        case 0:
            result = Data(payload) // store
        case 8:
            result = try Self.inflateRawDeflate(payload)
        default:
            throw SagaDizeError.unsupportedCompression(Int(e.method))
        }
        // zip хранит CRC-32 в центральном каталоге — сверяем, что распаковалось
        // именно то, что было записано (защита от тихой порчи данных).
        guard CRC32.check([UInt8](result)) == e.crc32 else {
            throw SagaDizeError.corruptData("crc32 mismatch (\(name)): данные повреждены или декодированы неверно")
        }
        return result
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
            // CRC-32 файла лежит в центральном каталоге, смещение 16.
            let crc = Int(d[off + 16]) | Int(d[off + 17]) << 8
                    | Int(d[off + 18]) << 16 | Int(d[off + 19]) << 24
            result.append(Entry(name: name, method: method, crc32: UInt32(crc),
                                compressedSize: compSize, localHeaderOffset: localOff))
            off += 46 + fnLen + exLen + cmLen
        }
        return result
    }

    /// Сырой DEFLATE (RFC 1951) — ровно то, что ожидает Apple COMPRESSION_ZLIB.
    /// Так устроены deflate-записи zip (.saga).
    static func inflateRawDeflate(_ payload: [UInt8]) throws -> Data {
        try zlibDecode(payload)
    }

    /// Полный zlib-поток (RFC 1950): 2-байтовый заголовок + сырой DEFLATE
    /// + 4-байтовый Adler-32. Кодек Apple заголовок не знает, поэтому снимаем
    /// его сами, декодируем «сердцевину» и сверяем Adler-32: если декодер
    /// соврёт, получим громкую ошибку здесь, а не испорченные данные ниже.
    static func inflateZlib(_ payload: [UInt8]) throws -> Data {
        guard payload.count > 6 else {
            throw SagaDizeError.corruptData("zlib: поток слишком короткий")
        }
        let cmf = Int(payload[0]), flg = Int(payload[1])
        guard cmf & 0x0F == 8 else {
            throw SagaDizeError.corruptData("zlib: не DEFLATE (CM=\(cmf & 0x0F))")
        }
        guard (cmf << 8 | flg) % 31 == 0 else {
            throw SagaDizeError.corruptData("zlib: неверная контрольная сумма заголовка")
        }
        let raw = Array(payload[2..<(payload.count - 4)])
        let expectedAdler = UInt32(payload[payload.count - 4]) << 24
            | UInt32(payload[payload.count - 3]) << 16
            | UInt32(payload[payload.count - 2]) << 8
            | UInt32(payload[payload.count - 1])
        let out = try zlibDecode(raw)
        guard Adler32.check([UInt8](out)) == expectedAdler else {
            throw SagaDizeError.corruptData("zlib: Adler-32 не сошёлся — декодер выдал мусор")
        }
        return out
    }

    /// Сырой DEFLATE через Compression. `COMPRESSION_ZLIB` == raw DEFLATE
    /// (RFC 1951, windowBits=-15 по документации Apple) — передаём поток
    /// как есть, без каких-либо обёрток.
    private static func zlibDecode(_ payload: [UInt8]) throws -> Data {
        var out = Data()
        var capacity = max(1024, payload.count * 8)
        while true {
            var output = [UInt8](repeating: 0, count: capacity)
            // compression_decode_buffer: байт записано, 0 — ошибка/мало места.
            let written = payload.withUnsafeBytes { rawIn -> Int in
                output.withUnsafeMutableBytes { rawOut -> Int in
                    compression_decode_buffer(
                        rawOut.baseAddress!.assumingMemoryBound(to: UInt8.self),
                        capacity,
                        rawIn.baseAddress!.assumingMemoryBound(to: UInt8.self),
                        payload.count,
                        nil,
                        COMPRESSION_ZLIB
                    )
                }
            }
            if written > 0 {
                out.append(contentsOf: output.prefix(written))
                return out
            } else {
                // Либо буфер мал, либо ошибка декодирования — растим и повторяем
                capacity *= 2
                if capacity > 1 << 30 { throw SagaDizeError.corruptData("zlib: слишком большой выход / ошибка декодирования") }
            }
        }
    }
}
