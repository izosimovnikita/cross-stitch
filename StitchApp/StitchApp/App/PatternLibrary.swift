
import Foundation
import SwiftUI
import PatternKit
import PDFPattern
import SagaDize

/// Хранилище паттернов и прогресса. Персистентность: JSON в Documents.
@MainActor
final class PatternLibrary: ObservableObject {
    @Published var patterns: [Pattern] = []
    @Published var progress: [UUID: ProgressTracker] = [:]
    @Published var importError: String?

    private let docsDir: URL = {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private var saveTask: Task<Void, Never>?

    init() {
        load()
        // Демо-паттерн всегда доступен (не персистится — генерируется заново)
        if !patterns.contains(where: { $0.name == "Гальшат (демо)" }) {
            let demo = DemoPattern.makeHeart()
            patterns.insert(demo, at: 0)
        }
    }

    // MARK: - Прогресс

    func tracker(for pattern: Pattern) -> ProgressTracker {
        progress[pattern.id] ?? ProgressTracker()
    }

    func mark(_ pattern: Pattern, index: Int) {
        var t = progress[pattern.id] ?? ProgressTracker()
        if t.mark(index) {
            progress[pattern.id] = t
            scheduleSave()
        }
    }

    func unmark(_ pattern: Pattern, index: Int) {
        var t = progress[pattern.id] ?? ProgressTracker()
        if t.unmark(index) {
            progress[pattern.id] = t
            scheduleSave()
        }
    }

    func resetProgress(_ pattern: Pattern) {
        progress[pattern.id] = ProgressTracker()
        scheduleSave()
    }

    // MARK: - Импорт

    func importPDF(from sourceURL: URL) {
        let destURL = docsDir.appendingPathComponent(sourceURL.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
        } catch {
            importError = "Не удалось скопировать файл: \(error.localizedDescription)"
            return
        }
        do {
            let pattern = try PDFPatternImporter.import(from: destURL)
            patterns.append(pattern)
            scheduleSave()
        } catch {
            importError = "Не удалось разобрать PDF: \(error.localizedDescription)"
        }
    }

    /// Импорт .saga/.dize: парсинг через пакет SagaDize (открытые парсеры
    /// из Cross Stitch Saga / Paradise). UUID паттерна детерминирован —
    /// повторный импорт того же файла сохраняет прогресс.
    func importSagaDize(from sourceURL: URL) {
        let ext = sourceURL.pathExtension.lowercased()
        let destURL = docsDir.appendingPathComponent(sourceURL.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
        } catch {
            importError = "Не удалось скопировать файл: \(error.localizedDescription)"
            return
        }
        do {
            let data = try Data(contentsOf: destURL)
            let (pattern, _) = try SagaDize.makePattern(
                data: data,
                fileExtension: ext,
                name: sourceURL.deletingPathExtension().lastPathComponent)
            // Повторный импорт: заменяем прежнюю копию паттерна (тот же id)
            patterns.removeAll { $0.id == pattern.id }
            patterns.append(pattern)
            scheduleSave()
        } catch {
            importError = "Не удалось разобрать .\(ext): \(error.localizedDescription)"
        }
    }

    func removePattern(_ pattern: Pattern) {
        patterns.removeAll { $0.id == pattern.id }
        progress[pattern.id] = nil
        // Best-effort: убираем скопированный при импорте исходный файл,
        // чтобы в Documents не копились осиротевшие .saga/.dize/.pdf.
        let stem = pattern.name
        if let files = try? FileManager.default.contentsOfDirectory(at: docsDir,
                                                                     includingPropertiesForKeys: nil) {
            for file in files where file.deletingPathExtension().lastPathComponent == stem {
                try? FileManager.default.removeItem(at: file)
            }
        }
        scheduleSave()
    }

    // MARK: - Персистентность

    private struct PersistedState: Codable {
        var patternsData: [Pattern]
        var markedByPattern: [String: [Int]]
    }

    private var stateURL: URL { docsDir.appendingPathComponent("stitchapp-state.json") }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func save() {
        let demoIDs = Set(patterns.filter { $0.name == "Гальшат (демо)" }.map { $0.id })
        let persisted = patterns.filter { !demoIDs.contains($0.id) }
        var marked: [String: [Int]] = [:]
        for (id, tracker) in progress where !demoIDs.contains(id) {
            marked[id.uuidString] = tracker.markedIndices
        }
        let state = PersistedState(patternsData: persisted, markedByPattern: marked)
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data) else { return }
        patterns = state.patternsData
        progress = [:]
        for (key, indices) in state.markedByPattern {
            if let id = UUID(uuidString: key) {
                progress[id] = ProgressTracker(markedIndices: indices)
            }
        }
    }
}
