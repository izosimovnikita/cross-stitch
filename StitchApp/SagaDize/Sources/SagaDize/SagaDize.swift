import Foundation
import PatternKit

/// Результат парсинга .saga/.dize — единый для обоих форматов.
public struct SagaDizeResult {
    public let w: Int
    public let h: Int
    public let palette: [StitchColor]
    public let cells: [Int?]
    /// Количество стежков по типам (full/half/half_r/half_l/knot/petite).
    public let stitchTypes: [String: Int]
    public let backStitchCount: Int

    public var stitchCount: Int { stitchTypes.values.reduce(0, +) }
    public var filledCells: Int { cells.filter { $0 != nil }.count }
}

/// Детерминированный UUID из строки (два FNV-1a хеша → 16 байт).
/// Используется вместо UUID(), чтобы повторный импорт одного и того же файла
/// сохранял прогресс по существующему паттерну.
func deterministicUUID(_ seed: String) -> UUID {
    var h1: UInt64 = 0xcbf29ce484222325
    var h2: UInt64 = 0x84222325cbf29ce4
    for b in seed.utf8 {
        h1 = (h1 ^ UInt64(b)) &* 0x100000001b3
        h2 = (h2 ^ (UInt64(b) &+ 0x5a)) &* 0x100000001b3
    }
    // ВАЖНО: UUID(uuidString:) принимает только строку с дефисами; 32 hex-символа
    // без дефисов дают nil, и старый код тихо подставлял случайный UUID()
    // (прогресс не сохранялся). Собираем UUID прямо из байтов хеша.
    var bytes = uuid_t()
    withUnsafeMutableBytes(of: &bytes) { buf in
        buf.storeBytes(of: h1.bigEndian, toByteOffset: 0, as: UInt64.self)
        buf.storeBytes(of: h2.bigEndian, toByteOffset: 8, as: UInt64.self)
    }
    return UUID(uuid: bytes)
}

public enum SagaDize {
    /// Разбирает данные .saga или .dize и возвращает Pattern + статистику.
    public static func parse(data: Data, fileExtension: String?, name: String?) throws -> SagaDizeResult {
        let result: SagaDizeResult
        switch (fileExtension ?? "").lowercased() {
        case "dize":
            result = try DizeParser.parse(data: data, name: name)
        case "saga":
            result = try SagaParser.parse(data: data, name: name)
        default:
            // Пытаемся по сигнатуре.
            if data.starts(with: Data("DIZE".utf8)) {
                result = try DizeParser.parse(data: data, name: name)
            } else {
                result = try SagaParser.parse(data: data, name: name)
            }
        }
        return result
    }

    /// Готовый Pattern для приложения. UUID детерминирован от имени и размера,
    /// чтобы повторный импорт того же файла сохранял прогресс.
    public static func makePattern(data: Data, fileExtension: String?, name: String?) throws -> (pattern: Pattern, result: SagaDizeResult) {
        let result = try parse(data: data, fileExtension: fileExtension, name: name)
        let patternName = name ?? "Без названия"
        // Детерминированный UUID из имени/размера: повторный импорт того же
        // файла даёт тот же id, поэтому прогресс сохраняется.
        let id = deterministicUUID("\(patternName)|\(result.w)x\(result.h)|\(result.stitchCount)")
        let pattern = buildPattern(id: id, name: patternName,
                                                 w: result.w, h: result.h,
                                                 palette: result.palette, cells: result.cells)
        return (pattern, result)
    }
}
