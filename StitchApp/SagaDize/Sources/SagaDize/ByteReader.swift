import Foundation

/// Big-endian читалок для бинарных форматов .dize / zip-централок.
/// Порт эталонного ref_parse/dize_ref.py (класс R).
struct ByteReader {
    private let data: [UInt8]
    private(set) var index: Int = 0

    init(_ data: Data) { self.data = [UInt8](data) }
    init(_ bytes: [UInt8]) { self.data = bytes }

    var remaining: Int { data.count - index }
    var isAtEnd: Bool { remaining == 0 }

    private mutating func take(_ n: Int) throws -> ArraySlice<UInt8> {
        guard index + n <= data.count else {
            throw SagaDizeError.corruptData("EOF: нужен read на \(n) байт на poz \(index), а всего байт \(data.count)")
        }
        let s = data[index..<(index + n)]
        index += n
        return s
    }

    mutating func u8() throws -> UInt8 {
        let b = try take(1)
        return b[b.startIndex]
    }

    mutating func ascii(_ n: Int) throws -> String {
        let b = try take(n)
        return String(decoding: b, as: UTF8.self)
    }

    mutating func u16() throws -> UInt16 {
        let b = try take(2)
        return UInt16(b[b.startIndex]) << 8 | UInt16(b[b.startIndex + 1])
    }

    mutating func i16() throws -> Int16 { Int16(bitPattern: try u16()) }

    mutating func u32() throws -> UInt32 {
        let b = try take(4)
        return UInt32(b[b.startIndex]) << 24 | UInt32(b[b.startIndex + 1]) << 16
             | UInt32(b[b.startIndex + 2]) << 8 | UInt32(b[b.startIndex + 3])
    }

    /// Python s16(): u16-длина + utf8-строка.
    mutating func s16() throws -> String {
        let n = Int(try u16())
        let b = try take(n)
        return String(decoding: b, as: UTF8.self)
    }

    mutating func skip(_ n: Int) throws { _ = try take(n) }

    /// Пропустить n байт и вернуть их (аналог take в Python-эталоне).
    mutating func skipAndTake(_ n: Int) throws -> [UInt8] { Array(try take(n)) }
}

/// Python-семантика // для отрицательных (floor-деление).
func floorDiv(_ a: Int, _ b: Int) -> Int {
    a >= 0 ? a / b : -((-a + b - 1) / b)
}
