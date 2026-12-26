
import SwiftUI
import UIKit

enum Theme {
    static let background = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let surface = Color(red: 0.13, green: 0.13, blue: 0.15)
    static let surfaceElevated = Color(red: 0.18, green: 0.18, blue: 0.21)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)
    static let accent = Color(red: 1.0, green: 0.62, blue: 0.12)     // оранжевый прогресс
    static let gridLine = Color.white.opacity(0.12)
    static let emptyCell = Color(red: 0.42, green: 0.44, blue: 0.46)
    static let symbolColor = Color.black.opacity(0.55)

    // MARK: - UIColor-дубликаты
    //
    // UIKit-холст (GridCanvas) рисуется через CGContext и не видит SwiftUI Color.
    // Значения полностью повторяют цвета выше, чтобы палитра не разъезжалась.
    static let canvasBackgroundUIColor = UIColor(red: 0.42, green: 0.44, blue: 0.46, alpha: 0.25) // emptyCell
    static let gridLineUIColor = UIColor(white: 1.0, alpha: 0.12)                                  // gridLine
    static let accentUIColor = UIColor(red: 1.0, green: 0.62, blue: 0.12, alpha: 1.0)              // accent
    static let textSecondaryUIColor = UIColor(white: 1.0, alpha: 0.60)                             // textSecondary
    static let surfaceUIColor = UIColor(red: 0.13, green: 0.13, blue: 0.15, alpha: 1.0)            // surface
}
  
