import SwiftUI

/// Легенда статистики: в обзоре — строки категорий по отдельности (тап
/// открывает drill-down), в drill-down — сверху кнопка «Категории» и одна
/// карточка со строками упражнений (паритет LegendSection).
struct LegendSection: View {
    let items: [StatsLegendRow]
    var onCategoryClick: (String?) -> Void

    private var isDrillDown: Bool {
        items.first?.category == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isDrillDown {
                Button {
                    onCategoryClick(nil)
                } label: {
                    Label(
                        String(localized: .overviewBackToCategories),
                        systemImage: "chevron.backward"
                    )
                }
                .buttonStyle(.bordered)
                makeLegendCardView(rows: items)
            } else {
                ForEach(items.indices, id: \.self) { index in
                    Button {
                        items[index].category.map { onCategoryClick($0) }
                    } label: {
                        makeLegendRowView(row: items[index])
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private extension LegendSection {
    /// Карточка drill-down: строки упражнений с разделителями.
    func makeLegendCardView(rows: [StatsLegendRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                if index > 0 {
                    Divider()
                        .padding(.horizontal, 16)
                }
                LegendItemContent(item: rows[index])
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// Строка-карточка категории обзора.
    func makeLegendRowView(row: StatsLegendRow) -> some View {
        LegendItemContent(item: row)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
