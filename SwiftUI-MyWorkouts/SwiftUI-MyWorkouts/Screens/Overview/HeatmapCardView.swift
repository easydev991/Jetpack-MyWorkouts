import SharedKit
import SwiftUI

// MARK: - Хитмап

/// Карточка хитмапа: сетка «7 дней в высоту, недели в ширину» из квадратов
/// 12pt со скруглением 3pt; уровень дня 0 — пустая ячейка, 1..4 — оттенки
/// зелёного. На «Год» сетка шире экрана — скроллится горизонтально внутри
/// карточки, подписи дней слева и легенда снизу остаются на месте
/// (паритет HeatmapCard).
struct HeatmapCardView: View {
    let heatmap: [HeatmapDayData]

    @Environment(\.colorScheme) private var colorScheme

    /// Геометрия ячейки хитмапа (паритет констант макета).
    private static let cell: CGFloat = 12
    private static let gap: CGFloat = 4
    private static let rows = 7

    /// Шкала зелёных уровней для текущей темы: в тёмной — обратный порядок,
    /// чтобы «больше записей» рисовалось светлее (паритет heatmapPalette).
    private var palette: [Color] {
        colorScheme == .dark ? heatmapGreens.reversed() : heatmapGreens
    }

    private var emptyColor: Color {
        colorScheme == .dark ? Color(.systemGray3) : Color(.systemGray5)
    }

    var body: some View {
        let columns = (heatmap.count + Self.rows - 1) / Self.rows
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                Canvas { context, _ in
                    for (index, day) in heatmap.enumerated() {
                        let rect = CGRect(
                            x: CGFloat(index / Self.rows) * (Self.cell + Self.gap),
                            y: CGFloat(index % Self.rows) * (Self.cell + Self.gap),
                            width: Self.cell,
                            height: Self.cell
                        )
                        let color = day.level == 0
                            ? emptyColor
                            : palette[min(Int(day.level) - 1, palette.count - 1)]
                        context.fill(
                            Path(roundedRect: rect, cornerRadius: 3),
                            with: .color(color)
                        )
                    }
                }
                .frame(
                    width: CGFloat(columns) * Self.cell + CGFloat(max(columns - 1, 0)) * Self.gap,
                    height: CGFloat(Self.rows) * Self.cell + CGFloat(Self.rows - 1) * Self.gap
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(heatmapAccessibilityLabel)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// Суммарное a11y-описание сетки (паритет a11y_activity_heatmap).
    private var heatmapAccessibilityLabel: String {
        let activeDays = heatmap.filter { $0.level > 0 }.count
        return String.localizedStringWithFormat(
            String(localized: "a11y_activity_heatmap"),
            activeDays
        )
    }
}
