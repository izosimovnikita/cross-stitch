import Foundation

public enum SagaDizeError: Error, CustomStringConvertible {
    case notAGalchatSaga
    case notADize
    case invalidBlock(String)
    case corruptData(String)
    case decryptionFailed
    case xmlFailed(String)
    case unsupportedCompression(Int)

    public var description: String {
        switch self {
        case .notAGalchatSaga: return "Файл не похож на .saga (нет hoop_*.xpub)"
        case .notADize: return "Файл не похож на .dize (нет магии DIZE)"
        case .invalidBlock(let t): return "Неверный блок: \(t)"
        case .corruptData(let s): return "Повреждённые данные: \(s)"
        case .decryptionFailed: return "Расшифровка xpub не удалась"
        case .xmlFailed(let s): return "Ошибка разбора XML: \(s)"
        case .unsupportedCompression(let m): return "Неподдерживаемый метод сжатия zip: \(m)"
        }
    }
}
