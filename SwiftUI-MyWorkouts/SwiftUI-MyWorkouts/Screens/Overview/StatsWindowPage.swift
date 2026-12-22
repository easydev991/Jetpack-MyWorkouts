import SharedKit
import SwiftUI

/// Страница окна пагера статистики: донат и легенда (или подсказка
/// пустого окна), записи drill-down ленивым списком. Drill-down
/// применяется только на странице текущего окна: во время свайпа соседняя
/// страница показывает обзор (паритет StatsPortraitPage).
struct StatsWindowPage: View {
    let state: StatsUiState
    let pageOffset: Int
    var onCategoryClick: (String?) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let page = StatsCharts.statsOf(state, offset: pageOffset)
        let selected = pageOffset == state.windowOffset ? state.selected : nil
        let showDrill = !page.drillGroups.isEmpty && selected != nil
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if page.drillGroups.isEmpty {
                    // Донат пустого окна: один нейтральный сектор — виден
                    // в обеих темах.
                    DonutChartView(slices: [DonutChartView.Slice(color: emptyDonutColor, sets: 1)])
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(String(localized: .overviewStatsEmpty))
                    Text(String(localized: .overviewStatsEmpty))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    DonutChartView(slices: StatsCharts.donutSlices(
                        page,
                        selected,
                        colors: state.categoryColors,
                        neutral: neutralColor
                    ))
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    LegendSection(
                        items: StatsCharts.legendItems(
                            page,
                            selected,
                            colors: state.categoryColors,
                            neutral: neutralColor
                        ),
                        onCategoryClick: onCategoryClick
                    )
                }
                if showDrill {
                    DrillEntriesList(
                        groups: page.drillGroups[selected ?? ""] ?? [],
                        today: KotlinDates.todayLocalDate(),
                        separator: String(localized: .entryValueSeparator)
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    /// Нейтральный цвет отсутствующей категории (паритет outline темы).
    private var neutralColor: Color {
        colorScheme == .dark ? Color(.systemGray2) : Color(.systemGray4)
    }

    private var emptyDonutColor: Color {
        colorScheme == .dark ? Color(.systemGray) : Color(.systemGray4)
    }
}
