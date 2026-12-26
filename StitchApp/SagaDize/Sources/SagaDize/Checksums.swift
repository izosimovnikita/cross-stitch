import Foundation

/// Контрольные суммы для проверки целостности данных формата.
/// Считаются на чистом Swift, независимо от кодека сжатия: если декодер
/// «соврёт» (например, COMPRESSION_ZLIB ожидает сырой DEFLATE, а ему
/// передали zlib-поток), ошибка станет громкой здесь, а не тихо
/// испорченными данными ниже по потоку.
enum Adler32 {
    /// Adler-32 из RFC 1950 (zlib): big-endian в последних 4 байтах потока.
    static func check(_ bytes: [UInt8]) -> UInt32 {
        var s1: UInt32 = 1
        var s2: UInt32 = 0
        for b in bytes {
            s1 = (s1 + UInt32(b)) % 65_521
            s2 = (s2 + s1) % 65_521
        }
        return (s2 << 16) | s1
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i in
        var c = UInt32(i)
        for _ in 0..<8 {
            c = (c & 1) == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1
        }
        return c
    }

    /// CRC-32 (IEEE, reflected) — как в zip: в центральном каталоге.
    static func check(_ bytes: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in bytes {
            c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8)
        }
        return c ^ 0xFFFF_FFFF
    }
}
