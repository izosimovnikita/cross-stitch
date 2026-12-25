
import Foundation
import PatternKit

/// Генерирует демо-паттерн «сердечко» — как в мокапе:
/// красное сердце (DMC 666) с синей обводкой (DMC 334).
enum DemoPattern {
    /// Фиксированный id, чтобы прогресс демо-паттерна переживал перезапуски.
    static let patternID = UUID(uuidString: "3C7D2B8E-1F4A-4E6B-9C2D-5A8F0E1B7C3D")!

    static func makeHeart() -> Pattern {
        let w = 41, h = 41
        let colors = [
            StitchColor(dmcNumber: 666, hex: "#E8112D"),  // index 0 — красное
            StitchColor(dmcNumber: 334, hex: "#3D6BC4"),  // index 1 — синяя обводка
            StitchColor(dmcNumber: 310, hex: "#000000"),  // index 2 — чёрный (символы/декор)
        ]

        // Внутренность сердца: (x²+y²-1)³ - x²·y³ ≤ 0
        func inside(_ x: Double, _ y: Double) -> Bool {
            let t = x * x + y * y - 1
            return t * t * t - x * x * y * y * y <= 0
        }

        var heart = [[Bool]](repeating: [Bool](repeating: false, count: w), count: h)
        for row in 0..<h {
            for col in 0..<w {
                // нормализуем в -1.1..1.1 (y вверх)
                let x = (Double(col) / Double(w - 1)) * 2.2 - 1.1
                let y = 1.1 - (Double(row) / Double(h - 1)) * 2.2
                heart[row][col] = inside(x, y)
            }
        }

        // Обводка: пустая клетка, соседняя с внутренней
        func isBorder(_ row: Int, _ col: Int) -> Bool {
            for dr in -1...1 { for dc in -1...1 {
                guard dr != 0 || dc != 0 else { continue }
                let r = row + dr, c = col + dc
                guard r >= 0, r < h, c >= 0, c < w, heart[r][c] else { continue }
                return true
            }}
            return false
        }

        var cells: [Int?] = Array(repeating: nil, count: w * h)
        for row in 0..<h {
            for col in 0..<w {
                if heart[row][col] {
                    cells[row * w + col] = 0
                } else if isBorder(row, col) {
                    cells[row * w + col] = 1
                }
            }
        }
        return Pattern(id: patternID, name: "Гальшат (демо)", width: w, height: h, colors: colors, cells: cells)
    }
}
