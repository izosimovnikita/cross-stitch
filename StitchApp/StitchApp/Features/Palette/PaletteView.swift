
import SwiftUI
import PatternKit

/// Палитра: поиск по номеру, статус цвета, выбор текущего.
struct PaletteView: View {
    @ObservedObject var model: StitchModel
    @State private var search = ""

    private var rows: [PatternColorProgress] {
        let all = model.progressRows()
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return all }
        return all.filter { matchesSearch($0, q: q) }
    }

    private func matchesSearch(_ row: PatternColorProgress, q: String) -> Bool {
        let c = model.pattern.colors[row.colorIndex]
        return c.dmcNumberDescription.lowercased().contains(q) || c.hex.lowercased().contains(q)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Палитра")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 14)

            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                TextField("DMC № или цвет", text: $search)
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(8)
            .background(Theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
            .padding()

            List(rows, id: \.colorIndex) { row in
                Button {
                    model.selectColor(row.colorIndex)
                    model.showPalette = false
                } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(colorForIndex(row.colorIndex))
                            .frame(width: 30, height: 30)
                            .overlay(Text(model.pattern.colors[row.colorIndex].symbol)
                                        .font(.caption2.bold())
                                        .foregroundStyle(.black.opacity(0.6)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(for: row.colorIndex))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(row.done) / \(row.total)")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        if row.isComplete {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if row.colorIndex == model.currentColorIndex {
                            Image(systemName: "checkmark.circle").foregroundStyle(Theme.accent)
                        }
                    }
                }
                .listRowBackground(row.colorIndex == model.currentColorIndex ? Theme.surfaceElevated : Theme.surface)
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

extension StitchColor {
    var dmcNumberDescription: String {
        dmcNumber > 0 ? String(dmcNumber) : hex
    }
}
