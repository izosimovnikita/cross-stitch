
import SwiftUI
import PatternKit

/// Список схем: карточки с миниатюрой и прогрессом, кнопка импорта.
struct SchemesListView: View {
    @EnvironmentObject var library: PatternLibrary
    @State private var showImporter = false
    @State private var selectedPattern: Pattern?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                List {
                    ForEach(library.patterns) { pattern in
                        PatternCard(pattern: pattern,
                                    tracker: library.tracker(for: pattern)) {
                            selectedPattern = pattern
                        }
                        .listRowBackground(Theme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Мои схемы")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.pdf, .data],
                          allowsMultipleSelection: false) { result in
                do {
                    let urls = try result.get()
                    guard let url = urls.first else { return }
                    // Sicherheitsbookmark: начинаем доступ к файлу Files app
                    let started = url.startAccessingSecurityScopedResource()
                    defer { if started { url.stopAccessingSecurityScopedResource() } }
                    // Маршрутизируем по расширению: раньше всё уходило в
                    // importPDF, и .saga/.dize молча падали в ошибку.
                    switch url.pathExtension.lowercased() {
                    case "saga", "dize":
                        library.importSagaDize(from: url)
                    default:
                        library.importPDF(from: url)
                    }
                } catch {
                    library.importError = "Не удалось открыть файл: \(error.localizedDescription)"
                }
            }
            // Ошибки импорта раньше нигде не показывались — теперь видно
            .alert("Импорт не удался", isPresented: Binding(
                get: { library.importError != nil },
                set: { if !$0 { library.importError = nil } }
            ), actions: {
                Button("OK", role: .cancel) {}
            }, message: {
                Text(library.importError ?? "")
            })
            .navigationDestination(item: $selectedPattern) { pattern in
                StitchGridView(pattern: pattern, library: library)
            }
        }
    }
}

struct PatternCard: View {
    let pattern: Pattern
    let tracker: ProgressTracker
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                MiniThumbnail(pattern: pattern, tracker: tracker)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 4) {
                    Text(pattern.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(pattern.width)×\(pattern.height) · \(pattern.colors.count) цветов")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    ProgressView(value: Double(tracker.count), total: Double(max(pattern.stitchCount, 1)))
                        .tint(Theme.accent)
                }
                Spacer()
            }
            .padding(.vertical, 4)
        }
    }
}

struct MiniThumbnail: View {
    let pattern: Pattern
    let tracker: ProgressTracker

    var body: some View {
        Canvas { context, size in
            let cellW = size.width / CGFloat(pattern.width)
            let cellH = size.height / CGFloat(pattern.height)
            for row in 0..<pattern.height {
                for col in 0..<pattern.width {
                    guard let c = pattern.colorIndex(atRow: row, col: col) else { continue }
                    let rect = CGRect(x: CGFloat(col) * cellW, y: CGFloat(row) * cellH,
                                      width: cellW, height: cellH)
                    let hex = pattern.colors[c].hex.replacingOccurrences(of: "#", with: "")
                    let color: Color = {
                        if hex.count == 6, let rgb = UInt64(hex, radix: 16) {
                            return Color(red: Double((rgb >> 16) & 0xFF) / 255,
                                         green: Double((rgb >> 8) & 0xFF) / 255,
                                         blue: Double(rgb & 0xFF) / 255)
                        }
                        return .gray
                    }()
                    let marked = tracker.marked.contains(row * pattern.width + col)
                    context.fill(Path(rect), with: .color(marked ? color.opacity(0.5) : color))
                }
            }
        }
    }
}
