import SwiftUI
import PatternKit

/// Плавающая нижняя панель инструментов.
struct BottomToolbar: View {
    @ObservedObject var model: StitchModel
    var onPalette: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            // 1. Текущая нить: квадрат окрашен в цвет выбранного символа
            //    (реактивно — @ObservedObject + @Published currentColorIndex).
            Button {
                onPalette()
            } label: {
                VStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(currentColor)
                        .frame(width: 34, height: 34)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Theme.gridLine, lineWidth: 1)
                        )
                    Text(colorLabel)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            // Режим: «Отметка» / «Смотреть». Управляет жестами канваса.
            toolButton(model.mode == .mark ? "hand.draw.fill" : "hand.raised.fill",
                       title: model.mode == .mark ? "Отметка" : "Смотреть",
                       active: model.mode == .mark) {
                model.toggleMode()
            }

            toolButton("arrow.uturn.backward", title: "Отмена") {
                model.undo()
            }
            .disabled(!model.canUndo)

            toolButton("viewfinder", title: "Изоляция", active: model.isolation) {
                model.isolation.toggle()
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18))
        .shadow(radius: 10, y: 4)
    }

    private var currentColor: Color {
        guard model.currentColorIndex < model.pattern.colors.count else { return Theme.accent }
        return model.pattern.colors[model.currentColorIndex].uiColor
    }

    private var colorLabel: String {
        let c = model.pattern.colors[model.currentColorIndex]
        return c.dmcNumber > 0 ? String(c.dmcNumber) : c.hex
    }

    private func toolButton(_ icon: String, title: String, active: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(active ? Theme.accent : Theme.textPrimary)
                    .frame(width: 34, height: 34)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(active ? Theme.accent : Theme.textSecondary)
            }
        }
        .buttonStyle(.plain)
    }
}
