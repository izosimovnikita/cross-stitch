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
/// Hex с ведущими нулями до 16 символов (UUID uuidString: требует ровно 8-4-4-4-12).
private func paddedHex(_ v: UInt64) -> String {
    let h = String(v, radix: 16)
    return String(repeating: "0", count: 16 - h.count) + h
}

func deterministicUUID(_ seed: String) -> UUID {
    var h1: UInt64 = 0xcbf29ce484222325
    var h2: UInt64 = 0x84222325cbf29ce4
    for b in seed.utf8 {
        h1 = (h1 ^ UInt64(b)) &* 0x100000001b3
        h2 = (h2 ^ (UInt64(b) &+ 0x5a)) &* 0x100000001b3
    }
    // ВАЖНО: UUID(uuidString:) принимает только строку с дефисами; 32 hex-символа
    // без дефисов дают nil, и старый код тихо подставлял случайный UUID()
    // (прогресс не сохранялся).
    // НЕ используем uuid_t()/withUnsafeMutableBytes: Swift-компилятор крэшится
    // на инициализации uuid_t ("failed to produce diagnostic", баг компилятора,
    // воспроизводится на Xcode 26.6). Собираем hex-строку вручную.
    let hex = paddedHex(h1) + paddedHex(h2)
    let s = Array(hex)
    func part(_ a: Int, _ b: Int) -> String { String(s[a..<b]) }
    let str = part(0, 8) + "-" + part(8, 12) + "-" + part(12, 16) + "-" +
              part(16, 20) + "-" + part(20, 32)
    return UUID(uuidString: str)!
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
