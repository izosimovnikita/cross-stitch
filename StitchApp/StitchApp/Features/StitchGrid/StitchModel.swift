
import SwiftUI
import PatternKit

enum GridMode {
    case view    // один палец — панорамирование/зум, отметка отключена
    case mark    // один палец — отметка (тап или проведение), панорама — двумя пальцами
}

/// ViewModel основного экрана вышивки.
@MainActor
final class StitchModel: ObservableObject {
    let pattern: Pattern
    let library: PatternLibrary

    @Published var progress: ProgressTracker
    @Published var currentColorIndex: Int
    @Published var mode: GridMode = .view
    @Published var blackAndWhite: Bool = false   // режим отображения: ч/б (по аналогии с «лампочкой»)
    @Published var showAxes: Bool = true         // центральные оси
    @Published var showRulers: Bool = true       // линейки с нумерацией по краям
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

    /// Одиночный тап: переключает отметку (только в режиме «Отметка»).
    func tap(atCell index: Int, completedColors: @escaping () -> Void) {
        guard mode == .mark, pattern.cell(atRow: index / pattern.width, col: index % pattern.width) != nil else { return }
        applyMark(index, to: !progress.marked.contains(index), completedColors: completedColors)
    }

    // MARK: - Проведение пальца (stroke)

    /// Первый попавшийся клеткой жест: фиксируем целевое состояние (противоположное
    /// текущему) и применяем его. Возвращает target, или nil, если жест игнорируется
    /// (не режим «Отметка» или пустая клетка).
    func beginStroke(atCell index: Int) -> Bool? {
        guard mode == .mark, pattern.cell(atRow: index / pattern.width, col: index % pattern.width) != nil else { return nil }
        let target = !progress.marked.contains(index)
        strokeTarget = target
        applyMark(index, to: target, completedColors: {})
        return target
    }

    /// Последующие клетки одного жеста — все в зафиксированном состоянии.
    func strokeCell(_ index: Int) {
        guard let target = strokeTarget,
              pattern.cell(atRow: index / pattern.width, col: index % pattern.width) != nil else { return }
        applyMark(index, to: target, completedColors: {})
    }

    func endStroke() { strokeTarget = nil }

    private var strokeTarget: Bool? = nil

    /// Общая точка применения отметки: undo-стек, хранилище, прогресс, проверка закрытия цвета.
    private func applyMark(_ index: Int, to marked: Bool, completedColors: @escaping () -> Void) {
        guard progress.marked.contains(index) != marked else { return }   // уже в нужном состоянии
        undoStack.append((index, !marked))
        if marked { library.mark(pattern, index: index) } else { library.unmark(pattern, index: index) }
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

    func setMode(_ m: GridMode) {
        if m != mode { strokeTarget = nil }
        mode = m
    }

    func toggleMode() { setMode(mode == .view ? .mark : .view) }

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
