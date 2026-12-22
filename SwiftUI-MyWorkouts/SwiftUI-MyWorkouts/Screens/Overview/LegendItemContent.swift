import SwiftUI

/// Содержимое строки легенды статистики: образец цвета, название, жирное
/// значение справа (паритет LegendItemContent).
struct LegendItemContent: View {
    let item: StatsLegendRow

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 4)
                .fill(item.color)
                .frame(width: 14, height: 14)
            Text(item.label)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            Text(item.valueText)
                .font(.body)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
