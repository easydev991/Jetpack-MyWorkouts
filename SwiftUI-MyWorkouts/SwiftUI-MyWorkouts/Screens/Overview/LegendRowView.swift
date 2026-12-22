import SwiftUI

/// Мини-легенда хитмапа «Активности»: «Меньше» + пять образцов + «Больше»,
/// прижаты вправо. Шкала — та же, что у ячеек сетки (паритет LegendRow).
/// Палитра — `heatmapGreens` из соседнего `ActivityScreen.swift`.
struct LegendRowView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            Text(String(localized: .activityLess))
                .font(.footnote)
                .foregroundStyle(.secondary)
            swatchesView
            Text(String(localized: .activityMore))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var palette: [Color] {
        colorScheme == .dark ? heatmapGreens.reversed() : heatmapGreens
    }
}

// MARK: - Фрагменты верстки

private extension LegendRowView {
    var swatchesView: some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(colorScheme == .dark ? Color(.systemGray3) : Color(.systemGray5))
                .frame(width: 10, height: 10)
            ForEach(palette.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(palette[index])
                    .frame(width: 10, height: 10)
            }
        }
    }
}
