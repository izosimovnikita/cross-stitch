
import SwiftUI
import PatternKit

enum GridTool {
    case mark    // один палец — отметить
    case erase   // ластик
}

/// ViewModel основного экрана вышивки.
@MainActor
final class StitchModel: ObservableObject {
    let pattern: Pattern
    let library: PatternLibrary

    @Published var progress: ProgressTracker
    @Published var currentColorIndex: Int
    @Published var tool: GridTool = .mark
    @Published var isolation: Bool = false
    @Published var zoom: CGFloat = 1.0
    @Published var pan: CGSize = .zero
    @Published var toast: String?          // «Цвет 334 закрыт!» и т.п.
    @Published var showPalette: Bool = false
    @Published var showProgress: Bool = false

    // Undo: (index клетки, было ли отмечено до действия)
    private var undoStack: [(index: Int, wasMarked: Bool)] = []

    init(pattern: Pattern, library: PatternLibrary) {
        self.pattern = pattern
        self.library = library
        self.progress = library.tracker(for: pattern)
        // Стартуем с первого незакрытого цвета
        let progressRows = pattern.progress(with: library.tracker(for: pattern))
        let totals = pattern.totalsByColor()
        self.currentColorIndex = pattern.nextIncompleteColor(from: progressRows)
            ?? pattern.colors.indices.first { (totals[$0] ?? 0) > 0 }
            ?? 0
    }

    // MARK: - Отметка клетки

    func tap(atCell index: Int, completedColors: @escaping () -> Void) {
        guard pattern.cell(atRow: index / pattern.width, col: index % pattern.width) != nil else { return }
        let wasMarked = progress.marked.contains(index)
        switch tool {
        case .mark:
            if wasMarked { undoStack.append((index, true)); library.unmark(pattern, index: index) }
            else {
                // авто-переход: если текущий цвет уже выбран не для этой клетки —
                // при первом действии просто отмечаем (цвет клетки может отличаться)
                undoStack.append((index, false)); library.mark(pattern, index: index)
            }
        case .erase:
            if wasMarked { undoStack.append((index, true)); library.unmark(pattern, index: index) }
        }
        syncProgress()
        checkColorCompleted(index, completedColors: completedColors)
    }

    func undo() {
        guard let op = undoStack.popLast() else { return }
        if op.wasMarked { library.mark(pattern, index: op.index) }
        else { library.unmark(pattern, index: op.index) }
        syncProgress()
    }

    var canUndo: Bool { !undoStack.isEmpty }

    func setTool(_ t: GridTool) {
        tool = t
    }

    // MARK: - Цвета

    func selectColor(_ idx: Int) {
        currentColorIndex = idx
    }

    /// Цвет, выбранный для клетки под курсором (для подсветки палитры).
    func colorIndexForCell(_ index: Int) -> Int? {
        pattern.colorIndex(atRow: index / pattern.width, col: index % pattern.width)
    }

    // MARK: - Прогресс

    func progressRows() -> [PatternColorProgress] {
        pattern.progress(with: progress)
    }

    /// Общий прогресс 0...1.
    var overallFraction: Double {
        pattern.overallFraction(with: progress)
    }

    private func syncProgress() {
        progress = library.tracker(for: pattern)
        objectWillChange.send()
    }

    private func checkColorCompleted(_ index: Int, completedColors: @escaping () -> Void) {
        guard let colorIdx = colorIndexForCell(index) else { return }
        let rows = progressRows()
        guard let row = rows.first(where: { $0.colorIndex == colorIdx }), row.isComplete else { return }
        // цвет закрыт — переключаемся на следующий незакрытый
        if let next = pattern.nextIncompleteColor(from: rows) {
            currentColorIndex = next
            let c = pattern.colors[next]
            toast = "Цвет \(c.dmcNumber > 0 ? String(c.dmcNumber) : c.hex) закрыт!"
            completedColors()
        } else {
            toast = "Паттерн полностью готов! 🎉"
            completedColors()
        }
    }

    func hideToast() { toast = nil }

    func resetZoom(around _: CGSize) {
        zoom = 1.0
        pan = .zero
    }
}
