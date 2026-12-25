
import SwiftUI
import PatternKit

/// Экран прогресса: общий круг + список цветов с барами.
struct ProgressSheet: View {
    @ObservedObject var model: StitchModel

    var body: some View {
        VStack(spacing: 16) {
            Text("Прогресс")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 14)

            ZStack {
                Circle().stroke(Theme.surfaceElevated, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: model.overallFraction)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack {
                    Text("\(Int(model.overallFraction * 100))%")
                        .font(.title.bold())
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(model.progress.count) / \(model.pattern.stitchCount)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 120, height: 120)
            .padding(.vertical, 8)

            List(model.progressRows(), id: \.colorIndex) { row in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(colorForIndex(row.colorIndex))
                        .frame(width: 22, height: 22)
                    Text(title(for: row.colorIndex))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text("\(row.done)/\(row.total)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    ProgressView(value: Double(row.done), total: Double(max(row.total, 1)))
                        .tint(row.isComplete ? .green : Theme.accent)
                        .frame(width: 80)
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .background(Theme.surface)
    }

    private func title(for idx: Int) -> String {
        let color = model.pattern.colors[idx]
        return color.dmcNumber > 0 ? "DMC \(color.dmcNumber)" : color.hex
    }

    private func colorForIndex(_ idx: Int) -> Color {
        let hex = model.pattern.colors[idx].hex.replacingOccurrences(of: "#", with: "")
        if hex.count == 6, let rgb = UInt64(hex, radix: 16) {
            return Color(red: Double((rgb >> 16) & 0xFF) / 255,
                         green: Double((rgb >> 8) & 0xFF) / 255,
                         blue: Double(rgb & 0xFF) / 255)
        }
        return .gray
    }
}
