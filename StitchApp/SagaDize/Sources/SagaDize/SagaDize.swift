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
        // Детерминированный UUID из имени/размера — тем же алгоритмом, что в PatternKit.
        let seed = Data("\(patternName)|\(result.w)x\(result.h)|\(result.stitchCount)".utf8)
        let id = UUID(md5: seed)
        let pattern = SagaDize.makePattern(id: id, name: patternName,
                                  w: result.w, h: result.h,
                                  palette: result.palette, cells: result.cells)
        return (pattern, result)
    }
}
