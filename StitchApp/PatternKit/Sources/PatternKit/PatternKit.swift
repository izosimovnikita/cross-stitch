
import Foundation
import SwiftUI

// MARK: - Цвет нитки (DMC)

public struct StitchColor: Identifiable, Equatable, Hashable, Codable {
    public let dmcNumber: Int
    public let hex: String
    public var symbol: String

    public var id: Int { dmcNumber }

    public init(dmcNumber: Int, hex: String, symbol: String = "") {
        self.dmcNumber = dmcNumber
        self.hex = hex
        self.symbol = symbol.isEmpty ? "\(dmcNumber)" : symbol
    }

    public var uiColor: Color {
        Color(hex: hex) ?? .gray
    }
}

// MARK: - Модель узора

public struct Pattern: Identifiable, Hashable, Equatable, Codable {
    public let id: UUID
    public var name: String
    public var width: Int          // количество столбцов
    public var height: Int         // количество строк
    public var colors: [StitchColor]
    /// Индекс цвета из `colors` для каждой клетки (строка-мажор: row * width + col).
    /// nil — пустая клетка.
    public var cells: [Int?]

    public init(id: UUID = UUID(), name: String, width: Int, height: Int, colors: [StitchColor], cells: [Int?]) {
        precondition(cells.count == width * height, "cells.count != width*height")
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        self.colors = colors
        self.cells = cells
    }

    public func colorIndex(atRow row: Int, col: Int) -> Int? {
        guard row >= 0, row < height, col >= 0, col < width else { return nil }
        return cells[row * width + col]
    }

    /// Сироним colorIndex — семантика «какой цвет в клетке (nil = пусто)».
    public func cell(atRow row: Int, col: Int) -> Int? { colorIndex(atRow: row, col: col) }

    /// Общее количество стежков (не пустых клеток) в узоре.
    public var stitchCount: Int { cells.filter { $0 != nil }.count }
}

// MARK: - Прогресс вышивания

public struct ProgressTracker: Equatable {
    public private(set) var marked: Set<Int>      // индексы клеток row*width+col

    public init() { marked = [] }

    public init(markedIndices: [Int]) {
        marked = Set(markedIndices)
    }

    public var markedIndices: [Int] { Array(marked) }
    public var count: Int { marked.count }

    public func isMarked(_ index: Int) -> Bool { marked.contains(index) }

    /// Отметить клетку. Возвращает false, если уже была отмечена.
    @discardableResult
    public mutating func mark(_ index: Int) -> Bool {
        guard !marked.contains(index) else { return false }
        marked.insert(index)
        return true
    }

    /// Снять отметку. Возвращает false, если не было отмечена.
    @discardableResult
    public mutating func unmark(_ index: Int) -> Bool {
        guard marked.contains(index) else { return false }
        marked.remove(index)
        return true
    }
}

// MARK: - Статистика по цветам

public struct ColorProgress: Identifiable, Equatable {
    public let colorIndex: Int
    public var total: Int
    public var done: Int

    public var id: Int { colorIndex }
    public var isComplete: Bool { done >= total && total > 0 }
    public var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
}

/// Синоним для читаемости в UI-слое.
public typealias PatternColorProgress = ColorProgress

public extension Pattern {
    /// Сколько стежков каждого цвета всего в узоре.
    func totalsByColor() -> [Int: Int] {
        var result: [Int: Int] = [:]
        for c in cells {
            if let idx = c { result[idx, default: 0] += 1 }
        }
        return result
    }

    /// Прогресс по каждому цвету на основе отмеченных клеток.
    func progress(with tracker: ProgressTracker) -> [ColorProgress] {
        let totals = totalsByColor()
        var done: [Int: Int] = [:]
        for index in tracker.markedIndices {
            if let colorIdx = cells[index] {
                done[colorIdx, default: 0] += 1
            }
        }
        return colors.indices.map { i in
            ColorProgress(colorIndex: i, total: totals[i] ?? 0, done: done[i] ?? 0)
        }.filter { $0.total > 0 }
    }

    /// Общий прогресс 0...1.
    public func overallFraction(with tracker: ProgressTracker) -> Double {
        let total = cells.filter { $0 != nil }.count
        guard total > 0 else { return 0 }
        return Double(tracker.count) / Double(total)
    }
}

// MARK: - Автовыбор следующего цвета

public extension Pattern {
    /// Первый незавершённый цвет (по порядку в палитре), начиная с `startFrom`.
    /// Используется для авто-перехода при завершении цвета.
    func nextIncompleteColor(from progress: [ColorProgress]) -> Int? {
        let doneSet = Set(progress.filter { $0.isComplete }.map { $0.colorIndex })
        let sorted = progress.sorted { $0.colorIndex < $1.colorIndex }
        return sorted.first(where: { !doneSet.contains($0.colorIndex) })?.colorIndex
    }
}

// MARK: - Color(hex:) helper

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = Int(s, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
