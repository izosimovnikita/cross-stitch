import Foundation
import PatternKit

/// Нормализация hex-цвета: '#rrggbb', '#aarrggbb' или 6/8 цифр без '#' -> '#rrggbb'.
func normalizeHex(_ raw: String) -> String {
    var s = raw.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("#") { s.removeFirst() }
    if s.count == 8 { s = String(s.suffix(6)) }   // ARGB -> RGB
    if s.count != 6 { return "#000000" }
    return "#" + s.lowercased()
}

/// Маппинг результата парсинга в общий для приложения Pattern.
func buildPattern(id: UUID, name: String, w: Int, h: Int,
                  palette: [StitchColor], cells: [Int?]) -> Pattern {
    Pattern(id: id, name: name, width: w, height: h, colors: palette, cells: cells)
}
