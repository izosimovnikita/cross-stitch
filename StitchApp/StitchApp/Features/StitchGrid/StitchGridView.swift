import SwiftUI
import PatternKit

/// Главный экран вышивки: canvas + нижний тулбар + панели.
struct StitchGridView: View {
    @EnvironmentObject var library: PatternLibrary
    @Environment(\.dismiss) private var dismiss
    @StateObject var model: StitchModel

    init(pattern: Pattern, library: PatternLibrary) {
        _model = StateObject(wrappedValue: StitchModel(pattern: pattern, library: library))
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                GridCanvasView(model: model,
                               onTap: { index in
                                   // Тост о закрытом цвете выставляет checkColorCompleted внутри модели.
                                   model.tap(atCell: index, completedColors: {})
                               },
                               onStrokeBegin: { index in
                                   model.beginStroke(atCell: index)
                               },
                               onStrokeCell: { index in
                                   model.strokeCell(index)
                               },
                               onStrokeEnd: { model.endStroke() })
                    .background(Theme.background)
            }

            // Тулбар снизу (решение 2026-12-25: плавающая нижняя панель)
            VStack {
                Spacer()
                BottomToolbar(model: model) {
                    model.showPalette.toggle()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }

            // Тост «цвет закрыт»
            if let toast = model.toast {
                VStack {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Theme.surfaceElevated, in: Capsule())
                        .shadow(radius: 8)
                        .padding(.top, 8)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        withAnimation { model.hideToast() }
                    }
                }
            }
        }
        .sheet(isPresented: $model.showPalette) {
            PaletteView(model: model)
                .presentationDetents([.medium, .large])
                .presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $model.showProgress) {
            ProgressSheet(model: model)
                .presentationDetents([.medium, .large])
                .presentationBackground(Theme.surface)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: { Image(systemName: "chevron.left") }
                    .tint(Theme.textPrimary)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.pattern.name)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(model.progress.count) из \(model.pattern.stitchCount) стёжков · \(Int(model.overallFraction * 100))%")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                displayToggles
                Button {
                    model.showProgress = true
                } label: {
                    Image(systemName: "chart.bar.fill")
                        .foregroundStyle(Theme.textPrimary)
                }
            }
            // полоса прогресса
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.surfaceElevated)
                        .frame(height: 4)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.accent)
                        .frame(width: geo.size.width * model.overallFraction, height: 4)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// Переключатели режима отображения: Ч/Б (лампочка), центральные оси, линейки.
    private var displayToggles: some View {
        HStack(spacing: 14) {
            Button {
                model.blackAndWhite.toggle()
            } label: {
                Image(systemName: model.blackAndWhite ? "lightbulb.fill" : "lightbulb")
                    .foregroundStyle(model.blackAndWhite ? Theme.accent : Theme.textPrimary)
            }
            .accessibilityLabel("Чёрно-белый режим")
            Button {
                model.showAxes.toggle()
            } label: {
                Image(systemName: model.showAxes ? "crosshair.circle.fill" : "crosshair.circle")
                    .foregroundStyle(model.showAxes ? Theme.accent : Theme.textPrimary)
            }
            .accessibilityLabel("Центральные оси")
            Button {
                model.showRulers.toggle()
            } label: {
                Image(systemName: model.showRulers ? "ruler.fill" : "ruler")
                    .foregroundStyle(model.showRulers ? Theme.accent : Theme.textPrimary)
            }
            .accessibilityLabel("Линейки")
        }
    }
}
