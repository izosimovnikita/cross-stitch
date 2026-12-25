
import Foundation
import PDFKit
import UIKit
import CoreGraphics
import PatternKit

/// Экспериментальный импорт PDF-схем:
/// 1) рендер первой страницы через PDFKit,
/// 2) эвристическая детекция размера клетки,
/// 3) сэмплирование центров клеток -> палитра + Pattern.
///
/// Эвристика пока упрощённая; для реальных 50+-цветных схем
/// (например, «Гальшат» 321x428) понадобится refinement:
/// анализ линий сетки и подгонка pitch по автокорреляции.
public enum PDFPatternImporter {

    public enum ImportError: Error, LocalizedError {
        case cannotOpenPDF
        case cannotRender
        case noGridFound

        public var errorDescription: String? {
            switch self {
            case .cannotOpenPDF: return "Не удалось открыть PDF"
            case .cannotRender: return "Не удалось отрендерить страницу"
            case .noGridFound: return "Сетка в PDF не найдена"
            }
        }
    }

    public static func `import`(from url: URL) throws -> Pattern {
        guard let document = PDFDocument(url: url),
              let page = document.page(at: 0) else { throw ImportError.cannotOpenPDF }
        guard let image = render(page: page, maxDimension: 1600) else { throw ImportError.cannotRender }
        guard let pixels = image.toRGBA8() else { throw ImportError.cannotRender }

        let width = pixels.width, height = pixels.height
        let bg = pixels.dominantEdgeColor()

        // 1. Оценка размера клетки по горизонтали через центр изображения
        let pitch = pixels.estimateCellPitch(background: bg)
        guard pitch >= 3 else { throw ImportError.noGridFound }

        // 2. Ограничивающий прямоугольник контента
        guard let bbox = pixels.contentBBox(background: bg) else { throw ImportError.noGridFound }
        let cols = Int(Double(bbox.width) / Double(pitch)).rounded(toMultipleOf: 1)
        let rows = Int(Double(bbox.height) / Double(pitch)).rounded(toMultipleOf: 1)
        guard cols > 0, rows > 0, cols <= 800, rows <= 1200 else { throw ImportError.noGridFound }

        // 3. Сэмплируем центры клеток
        var counts: [UInt32: Int] = [:]
        var raw: [UInt32] = []
        raw.reserveCapacity(cols * rows)
        for r in 0..<rows {
            for c in 0..<cols {
                let x = bbox.minX + Int((Double(c) + 0.5) * Double(pitch))
                let y = bbox.minY + Int((Double(r) + 0.5) * Double(pitch))
                let px = pixels.clampedColor(x: x, y: y)
                raw.append(px)
                counts[px, default: 0] += 1
            }
        }

        // 4. Палитра: цвета встречающиеся хотя бы в 0.1% клеток, фон отбрасываем
        let threshold = max(2, raw.count / 1000)
        var palette: [UInt32] = counts
            .filter { $0.key != bg && $0.value >= threshold }
            .sorted { $0.value > $1.value }
            .prefix(60)
            .map { $0.key }
        if palette.isEmpty { throw ImportError.noGridFound }
        // сортировка по яркости — стабильный порядок палитры
        palette.sort { luminance($0) > luminance($1) }

        let colors = palette.enumerated().map { idx, rgb in
            StitchColor(dmcNumber: 100 + idx, hex: rgb.hexString(), symbol: "")
        }
        let lookup = Dictionary(uniqueKeysWithValues: palette.enumerated().map { ($1, $0) })
        let cells: [Int?] = raw.map { rgb in
            rgb == bg ? nil : lookup[rgb]
        }

        let name = url.deletingPathExtension().lastPathComponent
        return Pattern(name: name, width: cols, height: rows, colors: colors, cells: cells)
    }

    // MARK: - Render

    private static func render(page: PDFPage, maxDimension: Int) -> UIImage? {
        let bounds = page.bounds(for: .mediaBox)
        let scale = min(Double(maxDimension) / max(bounds.width, bounds.height), 4.0)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.cgContext.scaleBy(x: scale, y: scale)
            ctx.cgContext.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
            page.draw(with: .mediaBox, to: ctx.cgContext)
        }
    }
}

// MARK: - Pixel buffer helpers

struct PixelBuffer {
    let width: Int
    let height: Int
    let data: [UInt8] // RGBA

    var count: Int { width * height }

    func color(x: Int, y: Int) -> UInt32? {
        guard x >= 0, x < width, y >= 0, y < height else { return nil }
        let i = (y * width + x) * 4
        return (UInt32(data[i]) << 16) | (UInt32(data[i+1]) << 8) | UInt32(data[i+2])
    }

    func clampedColor(x: Int, y: Int) -> UInt32 {
        color(x: min(max(x, 0), width - 1), y: min(max(y, 0), height - 1)) ?? 0xFFFFFF
    }

    /// Цвет, которого больше всего по краям кадра (/background).
    func dominantEdgeColor() -> UInt32 {
        var counts: [UInt32: Int] = [:]
        func add(_ x: Int, _ y: Int) {
            if let c = color(x: x, y: y) { counts[c, default: 0] += 1 }
        }
        for x in stride(from: 0, to: width, by: 4) { add(x, 0); add(x, height - 1) }
        for y in stride(from: 0, to: height, by: 4) { add(0, y); add(width - 1, y) }
        return counts.max { $0.value < $1.value }?.key ?? 0xFFFFFF
    }

    /// Оценка pitch клетки: медиана длин «однородных прогонов» на нескольких сканах.
    func estimateCellPitch(background: UInt32) -> Int {
        var runs: [Int] = []
        let scanRows = [height / 4, height / 2, (3 * height) / 4]
        for row in scanRows {
            var current = clampedColor(x: 0, y: row)
            var runStart = 0
            for x in 1..<width {
                let c = clampedColor(x: x, y: row)
                if c != current {
                    let len = x - runStart
                    if current != background, len >= 3, len <= 40 { runs.append(len) }
                    current = c
                    runStart = x
                }
            }
            let len = width - runStart
            if current != background, len >= 3, len <= 40 { runs.append(len) }
        }
        guard !runs.isEmpty else { return 0 }
        runs.sort()
        return runs[runs.count / 2]
    }

    /// BBox не-фонового контента.
    func contentBBox(background: UInt32) -> (minX: Int, minY: Int, width: Int, height: Int)? {
        var minX = width, minY = height, maxX = 0, maxY = 0
        var found = false
        for y in stride(from: 0, to: height, by: 2) {
            for x in stride(from: 0, to: width, by: 2) {
                if clampedColor(x: x, y: y) != background {
                    found = true
                    minX = min(minX, x); minY = min(minY, y)
                    maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
        }
        guard found, maxX > minX, maxY > minY else { return nil }
        return (minX, minY, maxX - minX + 1, maxY - minY + 1)
    }
}

extension UIImage {
    func toRGBA8() -> PixelBuffer? {
        guard let cg = self.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: &data, width: w, height: h,
                                  bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return PixelBuffer(width: w, height: h, data: data)
    }
}

extension UInt32 {
    func hexString() -> String {
        String(format: "#%02X%02X%02X", (self >> 16) & 0xFF, (self >> 8) & 0xFF, self & 0xFF)
    }
}

func luminance(_ rgb: UInt32) -> Double {
    let r = Double((rgb >> 16) & 0xFF)
    let g = Double((rgb >> 8) & 0xFF)
    let b = Double(rgb & 0xFF)
    return 0.299 * r + 0.587 * g + 0.114 * b
}

extension Int {
    func rounded(toMultipleOf _: Int) -> Int { self }
}
