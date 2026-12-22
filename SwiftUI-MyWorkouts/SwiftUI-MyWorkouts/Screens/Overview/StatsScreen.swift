import SharedKit
import SwiftUI

// Вкладка «Статистика» экрана обзора (паритет StatsScreen.kt, портрет):
// фиксированный блок «пикер периода + подпись дат окна», пейджер окон
// периода; страница окна — донат по категориям, легенда с drill-down
// в упражнения и список записей категории. Пустое окно — серый донат
// и подсказка «Нет тренировок за выбранный период». Субкомпоненты —
// соседние файлы (DonutChartView, LegendSection, DrillEntriesList…),
// чистые хелперы — Utilities/StatsCharts.swift.

/// Вкладка «Статистика» (паритет StatsScreen.kt, портрет): фиксированный
/// блок «пикер периода + подпись дат окна» сверху, под ним пейджер окон —
/// страницы в обратном порядке (актуальное окно — правая страница,
/// pageOf(offset) = maxOffset − offset): свайп вправо открывает более
/// раннее окно. Подпись дат окна остаётся при скрытом пикере (меньше двух
/// видимых периодов) и обновляется вместе с окном.
struct StatsScreen: View {
    let state: StatsUiState
    var onPeriodChange: (StatsPeriod) -> Void = { _ in }
    var onCategoryClick: (String?) -> Void = { _ in }
    var onWindowChange: (Int) -> Void = { _ in }

    var body: some View {
        let maxOffset = StatsCharts.maxStatsOffset(state)
        VStack(spacing: 6) {
            if state.visiblePeriods.count >= 2 {
                Picker(
                    String(localized: .overviewTitle),
                    selection: Binding(
                        get: { state.period },
                        set: onPeriodChange
                    )
                ) {
                    ForEach(state.visiblePeriods, id: \.name) { period in
                        Text(String(localized: String.LocalizationValue(period.labelKey))).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
            }
            Text(statsWindowLabel)
                .font(.footnote)
                .foregroundStyle(.secondary)
            TabView(selection: Binding(
                get: { maxOffset - state.windowOffset },
                set: { page in
                    let offset = maxOffset - page
                    if offset != state.windowOffset {
                        onWindowChange(offset)
                    }
                }
            )) {
                ForEach(0 ... maxOffset, id: \.self) { page in
                    StatsWindowPage(
                        state: state,
                        pageOffset: maxOffset - page,
                        onCategoryClick: onCategoryClick
                    )
                    .tag(page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // Смена периода сегментом — без анимации сдвига (design D10.3):
            // сброс windowOffset скачет selection, а внутреннюю анимацию
            // selection у TabView(.page) модификатор .animation не глушит —
            // пересоздание по identity не анимируется ни в одну сторону.
            // Свайп между окнами не затронут: identity стабильна внутри
            // периода.
            .id(state.period)
        }
    }

    /// Подпись дат окна состояния (паритет statsWindowLabelResource).
    private var statsWindowLabel: String {
        OverviewFormatting.formatStatsWindowLabel(
            window: state.window,
            period: state.period,
            locale: .current,
            separator: String(localized: .overviewMonthsSeparator)
        )
    }
}

#if DEBUG

// MARK: - Превью (locale ru; одно состояние — одно превью)

private struct StatsScreenPreviewContainer: View {
    let state: StatsUiState

    var body: some View {
        StatsScreen(state: state)
    }
}

#Preview("Статистика — неделя с данными") {
    StatsScreenPreviewContainer(state: OverviewDemoData.demoStatsState(period: .week))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — пустое окно") {
    StatsScreenPreviewContainer(state: StatsUiState(period: .week))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — drill-down PUSH") {
    StatsScreenPreviewContainer(state: OverviewDemoData.demoStatsState(period: .week, selected: "PUSH"))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — прошлое окно недели") {
    StatsScreenPreviewContainer(state: OverviewDemoData.demoStatsState(period: .week, windowOffset: 1))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — один видимый период, пикер скрыт") {
    StatsScreenPreviewContainer(state: OverviewDemoData.demoStatsState(period: .month, visiblePeriods: [.month]))
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
