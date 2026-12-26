import UIKit
import SwiftUI
import PatternKit

/// UIKit-холст схемы: панорамирование, зум, отметка тапом и проведением пальца.
///
/// Режимы:
/// - `.view` — один палец панорамирует, два — щипок. Отметка отключена.
/// - `.mark` — один палец отмечает (тап или drag с интерполяцией Брезенхэма),
///   панорамирование — двумя пальцами, зум — щипком.
///
/// Панорамирование всегда клэмпится: холст не может улететь за края вьюпорта.
struct GridCanvasView: UIViewRepresentable {
    let model: StitchModel
    var onTap: ((Int) -> Void)?
    var onStrokeBegin: ((Int) -> Bool?)?      // nil → жест игнорируется
    var onStrokeCell: ((Int) -> Void)?
    var onStrokeEnd: (() -> Void)?

    func makeUIView(context: Context) -> GridCanvas {
        let view = GridCanvas()
        view.onTap = onTap
        view.onStrokeBegin = onStrokeBegin
        view.onStrokeCell = onStrokeCell
        view.onStrokeEnd = onStrokeEnd
        return view
    }

    func updateUIView(_ uiView: GridCanvas, context: Context) {
        uiView.model = model
        uiView.onTap = onTap
        uiView.onStrokeBegin = onStrokeBegin
        uiView.onStrokeCell = onStrokeCell
        uiView.onStrokeEnd = onStrokeEnd
        uiView.mode = model.mode
        uiView.blackAndWhite = model.blackAndWhite
        uiView.showAxes = model.showAxes
        uiView.showRulers = model.showRulers
        uiView.setNeedsDisplay()
    }

    static func dismantleUIView(_ uiView: GridCanvas, context: Context) {
        uiView.onStrokeEnd?()
    }
}

final class GridCanvas: UIView {
    var model: StitchModel!
    var mode: GridMode = .view { didSet { applyModeToRecognizers() } }
    var blackAndWhite: Bool = false { didSet { if blackAndWhite != oldValue { setNeedsDisplay() } } }
    var showAxes: Bool = true { didSet { if showAxes != oldValue { setNeedsDisplay() } } }
    var showRulers: Bool = true { didSet { if showRulers != oldValue { setNeedsDisplay() } } }
    var onTap: ((Int) -> Void)?
    var onStrokeBegin: ((Int) -> Bool?)?
    var onStrokeCell: ((Int) -> Void)?
    var onStrokeEnd: (() -> Void)?

    /// Размер клетки в точках при масштабе 1.0.
    private let cellSize: CGFloat = 24
    /// Ширина/высота линейки (при включённых линейках).
    private let rulerSize: CGFloat = 28
    /// Оттенок хайлайтера для вышитых клеток (как в Cross Stitch Saga).
    private let highlighter = UIColor(red: 0.62, green: 0.36, blue: 0.93, alpha: 0.60)  // фиолетовый

    private var panRecognizer: UIPanGestureRecognizer!
    private var pinchRecognizer: UIPinchGestureRecognizer!
    private var tapRecognizer: UITapGestureRecognizer!
    private var drawRecognizer: UIPanGestureRecognizer!

    /// Текущий масштаб (1.0 = cellSize на клетку) и смещение в точках вьюпорта.
    private var scale: CGFloat = 1.0
    private var panOffset: CGPoint = .zero

    private var lastStrokeCell: (row: Int, col: Int)?
    private var strokeActive = false

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isMultipleTouchEnabled = true

        panRecognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        panRecognizer.delegate = self
        pinchRecognizer = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinchRecognizer.delegate = self
        tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tapRecognizer.numberOfTouchesRequired = 1
        drawRecognizer = UIPanGestureRecognizer(target: self, action: #selector(handleDraw(_:)))
        drawRecognizer.maximumNumberOfTouches = 1
        drawRecognizer.minimumNumberOfTouches = 1
        drawRecognizer.delegate = self
        drawRecognizer.require(toFail: tapRecognizer)   // тап не срабатывает, если начался drag
        addGestureRecognizer(panRecognizer)
        addGestureRecognizer(pinchRecognizer)
        addGestureRecognizer(tapRecognizer)
        addGestureRecognizer(drawRecognizer)
        // Начальный режим: didSet не сработает, если mode уже равен значению по умолчанию.
        applyModeToRecognizers()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard model != nil else { return }
        panOffset = clampedOffset(panOffset)
        setNeedsDisplay()
    }

    // MARK: - Режимы жестов

    private func applyModeToRecognizers() {
        switch mode {
        case .view:
            panRecognizer.minimumNumberOfTouches = 1
            panRecognizer.maximumNumberOfTouches = 2
            drawRecognizer.isEnabled = false
        case .mark:
            // Один палец рисует, панорамирование — двумя пальцами.
            panRecognizer.minimumNumberOfTouches = 2
            panRecognizer.maximumNumberOfTouches = 2
            drawRecognizer.isEnabled = true
        }
    }

    // MARK: - Координаты

    /// Начало сетки в координатах вьюпорта (с учётом линейки).
    private var gridOrigin: CGPoint {
        CGPoint(x: showRulers ? rulerSize : 0, y: showRulers ? rulerSize : 0)
    }

    private func cell(at point: CGPoint) -> (row: Int, col: Int)? {
        let local = CGPoint(x: (point.x - gridOrigin.x - panOffset.x) / (cellSize * scale),
                            y: (point.y - gridOrigin.y - panOffset.y) / (cellSize * scale))
        let row = Int(floor(local.y)), col = Int(floor(local.x))
        guard row >= 0, row < model.pattern.height, col >= 0, col < model.pattern.width else { return nil }
        return (row, col)
    }

    private func clampedOffset(_ offset: CGPoint) -> CGPoint {
        let content = CGSize(width: CGFloat(model.pattern.width) * cellSize * scale,
                             height: CGFloat(model.pattern.height) * cellSize * scale)
        let avail = CGSize(width: bounds.width - (showRulers ? rulerSize : 0),
                           height: bounds.height - (showRulers ? rulerSize : 0))
        guard avail.width > 0, avail.height > 0 else { return offset }
        func clampAxis(_ v: CGFloat, content: CGFloat, avail: CGFloat) -> CGFloat {
            if content <= avail { return (avail - content) / 2 }  // центрируем, если холст меньше экрана
            return min(0, max(v, avail - content))
        }
        return CGPoint(x: clampAxis(offset.x, content: content.width, avail: avail.width),
                       y: clampAxis(offset.y, content: content.height, avail: avail.height))
    }

    // MARK: - Жесты

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let delta = recognizer.translation(in: self)
        switch recognizer.state {
        case .changed:
            panOffset = clampedOffset(CGPoint(x: panOffset.x + delta.x, y: panOffset.y + delta.y))
            recognizer.setTranslation(.zero, in: self)
            setNeedsDisplay()
        case .ended, .cancelled, .failed:
            recognizer.setTranslation(.zero, in: self)
            panOffset = clampedOffset(panOffset)
            setNeedsDisplay()
        default: break
        }
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        let center = recognizer.location(in: self)
        switch recognizer.state {
        case .changed:
            let factor = recognizer.scale
            let newScale = min(8, max(0.25, scale * factor))
            let ratio = newScale / scale
            // Масштабируем вокруг точки касания, чтобы холст не «прыгал».
            panOffset = CGPoint(x: center.x - (center.x - panOffset.x) * ratio,
                                y: center.y - (center.y - panOffset.y) * ratio)
            scale = newScale
            recognizer.scale = 1.0
            panOffset = clampedOffset(panOffset)
            setNeedsDisplay()
        case .ended, .cancelled, .failed:
            recognizer.scale = 1.0
            panOffset = clampedOffset(panOffset)
            setNeedsDisplay()
        default: break
        }
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard mode == .mark, recognizer.state == .ended else { return }
        guard let cell = cell(at: recognizer.location(in: self)) else { return }
        onTap?(cell.row * model.pattern.width + cell.col)
        setNeedsDisplay()
    }

    @objc private func handleDraw(_ recognizer: UIPanGestureRecognizer) {
        guard mode == .mark else { return }
        switch recognizer.state {
        case .began:
            guard let cell = cell(at: recognizer.location(in: self)) else { return }
            strokeActive = onStrokeBegin?(cell.row * model.pattern.width + cell.col) != nil
            lastStrokeCell = strokeActive ? cell : nil
        case .changed:
            guard strokeActive else { return }
            guard let current = cell(at: recognizer.location(in: self)) else {
                // Палец ушёл за сетку — сбрасываем якорь, чтобы при возврате не
                // провести Брезенхэмом «мост» через весь холст.
                lastStrokeCell = nil
                return
            }
            if let last = lastStrokeCell, (last.row, last.col) != (current.row, current.col) {
                for point in Self.bresenham(from: last, to: current) where point != last {
                    onStrokeCell?(point.row * model.pattern.width + point.col)
                }
            } else if lastStrokeCell == nil {
                onStrokeCell?(current.row * model.pattern.width + current.col)
            }
            lastStrokeCell = current
            setNeedsDisplay()
        case .ended, .cancelled, .failed:
            if strokeActive { onStrokeEnd?() }
            strokeActive = false
            lastStrokeCell = nil
            setNeedsDisplay()
        default: break
        }
    }

    /// Линия Брезенхэма между двумя клетками (включительно).
    private static func bresenham(from a: (row: Int, col: Int), to b: (row: Int, col: Int)) -> [(row: Int, col: Int)] {
        var x0 = a.col, y0 = a.row
        let x1 = b.col, y1 = b.row
        let dx = abs(x1 - x0), dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        var points: [(row: Int, col: Int)] = []
        while true {
            points.append((row: y0, col: x0))
            if x0 == x1 && y0 == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x0 += sx }
            if e2 <= dx { err += dx; y0 += sy }
        }
        return points
    }

    // MARK: - Отрисовка

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), model != nil else { return }
        let pattern = model.pattern
        let s = cellSize * scale
        let origin = gridOrigin
        let marked = model.progress.marked
        let isolate = model.isolation
        let current = model.currentColorIndex

        // Видимая область клеток (culling — иначе 321×428 клеток на каждый кадр).
        let minCol = max(0, Int(floor((-panOffset.x) / s)))
        let maxCol = min(pattern.width - 1, Int(floor((bounds.width - origin.x - panOffset.x) / s)))
        let minRow = max(0, Int(floor((-panOffset.y) / s)))
        let maxRow = min(pattern.height - 1, Int(floor((bounds.height - origin.y - panOffset.y) / s)))
        guard maxCol >= minCol, maxRow >= minRow else { return }

        // 1. Заливка клеток (только видимые).
        for row in minRow...maxRow {
            for col in minCol...maxCol {
                let index = row * pattern.width + col
                let fill: UIColor?
                if blackAndWhite {
                    fill = .white
                } else if let threadIndex = pattern.cells[index] {
                    fill = UIColor(hex: pattern.colors[threadIndex].hex)
                } else {
                    fill = Theme.canvasBackgroundUIColor
                }
                guard let fill else { continue }
                if isolate, let threadIndex = pattern.cells[index], threadIndex != current {
                    context.setFillColor(fill.withAlphaComponent(0.25).cgColor)
                } else {
                    context.setFillColor(fill.cgColor)
                }
                context.fill(CGRect(x: origin.x + panOffset.x + CGFloat(col) * s,
                                    y: origin.y + panOffset.y + CGFloat(row) * s,
                                    width: s, height: s))
            }
        }

        // 2. Хайлайтер вышитых клеток (полупрозрачный, читается на любом фоне).
        context.setFillColor(highlighter.cgColor)
        for row in minRow...maxRow {
            for col in minCol...maxCol {
                let index = row * pattern.width + col
                guard marked.contains(index) else { continue }
                context.fill(CGRect(x: origin.x + panOffset.x + CGFloat(col) * s,
                                    y: origin.y + panOffset.y + CGFloat(row) * s,
                                    width: s, height: s))
            }
        }

        // 3. Символы (поверх хайлайтера, для тёмных клеток — инверсия).
        let font = UIFont.monospacedSystemFont(ofSize: max(4, s * 0.5), weight: .bold)
        for row in minRow...maxRow {
            for col in minCol...maxCol {
                let index = row * pattern.width + col
                guard let threadIndex = pattern.cells[index], threadIndex < pattern.colors.count else { continue }
                let symbol = pattern.colors[threadIndex].symbol
                guard !symbol.isEmpty else { continue }
                let symbolColor: UIColor
                if blackAndWhite {
                    symbolColor = .black
                } else if Self.isDark(UIColor(hex: pattern.colors[threadIndex].hex) ?? .black) {
                    symbolColor = .white
                } else {
                    symbolColor = UIColor.black.withAlphaComponent(0.75)
                }
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: symbolColor]
                let textSize = symbol.size(withAttributes: attrs)
                let rect = CGRect(x: origin.x + panOffset.x + CGFloat(col) * s + (s - textSize.width) / 2,
                                  y: origin.y + panOffset.y + CGFloat(row) * s + (s - textSize.height) / 2,
                                  width: textSize.width, height: textSize.height)
                symbol.draw(in: rect, withAttributes: attrs)
            }
        }

        // 4. Сетка 1×1 и жирные линии каждые 10 клеток.
        context.setStrokeColor(Theme.gridLineUIColor.withAlphaComponent(0.35).cgColor)
        context.setLineWidth(0.5)
        for col in minCol...maxCol {
            let x = origin.x + panOffset.x + CGFloat(col) * s
            context.move(to: CGPoint(x: x, y: origin.y + panOffset.y + CGFloat(minRow) * s))
            context.addLine(to: CGPoint(x: x, y: origin.y + panOffset.y + CGFloat(maxRow + 1) * s))
            context.strokePath()
        }
        for row in minRow...maxRow {
            let y = origin.y + panOffset.y + CGFloat(row) * s
            context.move(to: CGPoint(x: origin.x + panOffset.x + CGFloat(minCol) * s, y: y))
            context.addLine(to: CGPoint(x: origin.x + panOffset.x + CGFloat(maxCol + 1) * s, y: y))
            context.strokePath()
        }
        context.setStrokeColor(Theme.gridLineUIColor.cgColor)
        context.setLineWidth(2.0)
        for col in stride(from: 0, through: pattern.width, by: 10) where col >= minCol && col <= maxCol + 1 {
            let x = origin.x + panOffset.x + CGFloat(col) * s
            context.move(to: CGPoint(x: x, y: origin.y + panOffset.y))
            context.addLine(to: CGPoint(x: x, y: origin.y + panOffset.y + CGFloat(pattern.height) * s))
            context.strokePath()
        }
        for row in stride(from: 0, through: pattern.height, by: 10) where row >= minRow && row <= maxRow + 1 {
            let y = origin.y + panOffset.y + CGFloat(row) * s
            context.move(to: CGPoint(x: origin.x + panOffset.x, y: y))
            context.addLine(to: CGPoint(x: origin.x + panOffset.x + CGFloat(pattern.width) * s, y: y))
            context.strokePath()
        }

        // 5. Центральные оси (в центре схемы).
        if showAxes {
            let cx = origin.x + panOffset.x + CGFloat(pattern.width) * s / 2
            let cy = origin.y + panOffset.y + CGFloat(pattern.height) * s / 2
            context.setStrokeColor(Theme.accentUIColor.withAlphaComponent(0.9).cgColor)
            context.setLineWidth(2.0)
            context.move(to: CGPoint(x: cx, y: origin.y + panOffset.y))
            context.addLine(to: CGPoint(x: cx, y: origin.y + panOffset.y + CGFloat(pattern.height) * s))
            context.strokePath()
            context.move(to: CGPoint(x: origin.x + panOffset.x, y: cy))
            context.addLine(to: CGPoint(x: origin.x + panOffset.x + CGFloat(pattern.width) * s, y: cy))
            context.strokePath()
        }

        // 6. Линейки (sticky — рисуются в координатах вьюпорта, не следуют за панорамированием).
        if showRulers {
            drawRuler(context: context, axis: .horizontal, size: bounds.width, ruler: rulerSize,
                      cellSize: s, offset: panOffset.x, count: pattern.width)
            drawRuler(context: context, axis: .vertical, size: bounds.height, ruler: rulerSize,
                      cellSize: s, offset: panOffset.y, count: pattern.height)
        }
    }

    private func drawRuler(context: CGContext, axis: RulerAxis, size: CGFloat, ruler: CGFloat,
                           cellSize: CGFloat, offset: CGFloat, count: Int) {
        let origin = gridOrigin
        let majorStep = 10
        let font = UIFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.textSecondaryUIColor]
        context.setStrokeColor(Theme.gridLineUIColor.cgColor)
        context.setLineWidth(1.0)

        func label(_ text: String, at point: CGPoint) {
            let textSize = text.size(withAttributes: attrs)
            let rect = CGRect(x: point.x - textSize.width / 2, y: point.y - textSize.height / 2,
                              width: textSize.width, height: textSize.height)
            text.draw(in: rect, withAttributes: attrs)
        }

        // Граница линейки и «дорожка».
        context.setFillColor(Theme.surfaceUIColor.withAlphaComponent(0.85).cgColor)
        switch axis {
        case .horizontal:
            context.fill(CGRect(x: 0, y: 0, width: size, height: ruler))
            context.move(to: CGPoint(x: 0, y: ruler))
            context.addLine(to: CGPoint(x: size, y: ruler))
        case .vertical:
            context.fill(CGRect(x: 0, y: 0, width: ruler, height: size))
            context.move(to: CGPoint(x: ruler, y: 0))
            context.addLine(to: CGPoint(x: ruler, y: size))
        }
        context.strokePath()

        // Деления каждые 10 клеток.
        for index in stride(from: 0, through: count, by: majorStep) {
            let pos = (axis == .horizontal ? origin.x : origin.y) + offset + CGFloat(index) * cellSize
            switch axis {
            case .horizontal:
                guard pos >= 0, pos <= size else { continue }
                context.move(to: CGPoint(x: pos, y: ruler))
                context.addLine(to: CGPoint(x: pos, y: ruler - 8))
                context.strokePath()
                label("\(index)", at: CGPoint(x: pos, y: ruler / 2 - 4))
            case .vertical:
                guard pos >= 0, pos <= size else { continue }
                context.move(to: CGPoint(x: ruler, y: pos))
                context.addLine(to: CGPoint(x: ruler - 8, y: pos))
                context.strokePath()
                label("\(index)", at: CGPoint(x: ruler / 2 - 4, y: pos))
            }
        }
        // Мелкие деления каждые 5 клеток.
        context.setStrokeColor(Theme.gridLineUIColor.withAlphaComponent(0.5).cgColor)
        for index in stride(from: 5, through: count, by: 5) where index % majorStep != 0 {
            let pos = (axis == .horizontal ? origin.x : origin.y) + offset + CGFloat(index) * cellSize
            switch axis {
            case .horizontal:
                guard pos >= 0, pos <= size else { continue }
                context.move(to: CGPoint(x: pos, y: ruler))
                context.addLine(to: CGPoint(x: pos, y: ruler - 4))
                context.strokePath()
            case .vertical:
                guard pos >= 0, pos <= size else { continue }
                context.move(to: CGPoint(x: ruler, y: pos))
                context.addLine(to: CGPoint(x: ruler - 4, y: pos))
                context.strokePath()
            }
        }
    }

    private enum RulerAxis { case horizontal, vertical }

    private static func isDark(_ color: UIColor) -> Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b < 0.5
    }
}

extension GridCanvas: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Панорама/щипок/рисование могут идти одновременно (разные числа пальцев).
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Тап должен проигрывать drag-жесту, иначе тап срабатывает и после проведения.
        if gestureRecognizer === tapRecognizer && otherGestureRecognizer === drawRecognizer { return true }
        return false
    }
}

private extension UIColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = Int(s, radix: 16) else { return nil }
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255,
                  green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
