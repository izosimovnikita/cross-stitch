
import SwiftUI
import PatternKit

/// Canvas-отрисовка сетки: клетки, символы «X» на отмеченных,
/// линии сетки при достаточном зуме, изоляция (затемнение).
struct GridCanvas: View {
    @ObservedObject var model: StitchModel
    @State private var lastPan: CGSize = .zero
    @State private var lastZoom: CGFloat = 1.0
    @State private var dragStartPan: CGSize = .zero
    @State private var didDrag = false

    private let palette = [
        Color(red: 0.91, green: 0.07, blue: 0.18),
        Color(red: 0.24, green: 0.42, blue: 0.77),
        Color(red: 0.0, green: 0.0, blue: 0.0),
        Color(red: 0.95, green: 0.85, blue: 0.2),
        Color(red: 0.1, green: 0.5, blue: 0.2),
        Color(red: 0.8, green: 0.4, blue: 0.1),
        Color(red: 0.5, green: 0.2, blue: 0.6),
        Color(red: 0.1, green: 0.6, blue: 0.7),
        Color(red: 0.9, green: 0.6, blue: 0.7),
        Color(red: 0.4, green: 0.4, blue: 0.4),
    ]

    var body: some View {
        GeometryReader { geo in
            let cellBase = min(geo.size.width, geo.size.height) / CGFloat(max(model.pattern.width, model.pattern.height)) * 0.96
            let cell = cellBase * model.zoom
            let contentW = cell * CGFloat(model.pattern.width)
            let contentH = cell * CGFloat(model.pattern.height)
            let offsetX = (geo.size.width - contentW) / 2 + model.pan.width
            let offsetY = (geo.size.height - contentH) / 2 + model.pan.height

            Canvas { context, _ in
                let marked = model.progress.marked
                for row in 0..<model.pattern.height {
                    for col in 0..<model.pattern.width {
                        guard let colorIdx = model.colorIndexForCell(row * model.pattern.width + col) else { continue }
                        let rect = CGRect(x: offsetX + CGFloat(col) * cell,
                                          y: offsetY + CGFloat(row) * cell,
                                          width: cell, height: cell)
                        let isMarked = marked.contains(row * model.pattern.width + col)
                        let isCurrent = colorIdx == model.currentColorIndex && model.isolation
                        var opacity = 1.0
                        if model.isolation && !isCurrent { opacity = 0.15 }

                        context.opacity = opacity
                        // пустая клетка (фон схемы)
                        if model.pattern.cells[row * model.pattern.width + col] == nil {
                            context.fill(Path(rect), with: .color(Theme.emptyCell.opacity(0.25)))
                        } else {
                            context.fill(Path(rect), with: .color(color(for: colorIdx)))
                        }
                        if isMarked {
                            // символ X поверх клетки
                            var path = Path()
                            path.move(to: CGPoint(x: rect.minX + cell * 0.2, y: rect.minY + cell * 0.2))
                            path.addLine(to: CGPoint(x: rect.maxX - cell * 0.2, y: rect.maxY - cell * 0.2))
                            path.move(to: CGPoint(x: rect.maxX - cell * 0.2, y: rect.minY + cell * 0.2))
                            path.addLine(to: CGPoint(x: rect.minX + cell * 0.2, y: rect.maxY - cell * 0.2))
                            context.stroke(path, with: .color(.black.opacity(0.6)),
                                           lineWidth: max(0.5, cell * 0.08))
                        }
                    }
                }
                // линии сетки при увеличении
                if cell >= 6 {
                    var grid = Path()
                    for col in 0...model.pattern.width {
                        let x = offsetX + CGFloat(col) * cell
                        grid.move(to: CGPoint(x: x, y: offsetY))
                        grid.addLine(to: CGPoint(x: x, y: offsetY + contentH))
                    }
                    for row in 0...model.pattern.height {
                        let y = offsetY + CGFloat(row) * cell
                        grid.move(to: CGPoint(x: offsetX, y: y))
                        grid.addLine(to: CGPoint(x: offsetX + contentW, y: y))
                    }
                    context.stroke(grid, with: .color(Theme.gridLine), lineWidth: 0.5)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !didDrag {
                                if abs(value.translation.width) > 4 || abs(value.translation.height) > 4 {
                                    // начало жеста: фиксируем базовую точку панорамы ДО сдвига.
                                    // Важно: НЕ обновлять dragStartPan в onChange(model.pan),
                                    // иначе база плывёт за пальцем и смещения суммируются
                                    // экспоненциально — холст улетает.
                                    didDrag = true
                                    dragStartPan = model.pan
                                }
                            }
                            if didDrag {
                                // ограничиваем пан, чтобы контент не уходил полностью за экран
                                let maxPanX = max(0, (contentW - geo.size.width) / 2 + cell * 2)
                                let maxPanY = max(0, (contentH - geo.size.height) / 2 + cell * 2)
                                model.pan = CGSize(
                                    width: min(max(dragStartPan.width + value.translation.width, -maxPanX), maxPanX),
                                    height: min(max(dragStartPan.height + value.translation.height, -maxPanY), maxPanY))
                            }
                        }
                        .onEnded { value in
                            if didDrag {
                                didDrag = false
                            } else {
                                // тап — отметить/стереть клетку под точкой
                                let col = Int((value.location.x - offsetX) / cell)
                                let row = Int((value.location.y - offsetY) / cell)
                                if row >= 0, row < model.pattern.height,
                                   col >= 0, col < model.pattern.width {
                                    model.tap(atCell: row * model.pattern.width + col) { }
                                }
                            }
                        }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        // инкрементально: zoom *= (текущий/последний magnification)
                        let delta = value.magnification / lastZoom
                        model.zoom = min(max(model.zoom * delta, 0.5), 12.0)
                        lastZoom = value.magnification
                    }
                    .onEnded { _ in
                        lastZoom = 1.0
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.easeOut(duration: 0.2)) {
                    model.resetZoom(around: .zero)
                }
            }

        }
    }

    private func color(for idx: Int) -> Color {
        if idx < palette.count { return palette[idx] }
        // Fallback: из hex паттерна
        let hex = model.pattern.colors[idx].hex.replacingOccurrences(of: "#", with: "")
        if hex.count == 6, let rgb = UInt64(hex, radix: 16) {
            let r = Double((rgb >> 16) & 0xFF) / 255
            let g = Double((rgb >> 8) & 0xFF) / 255
            let b = Double(rgb & 0xFF) / 255
            return Color(red: r, green: g, blue: b)
        }
        return .gray
    }
}
