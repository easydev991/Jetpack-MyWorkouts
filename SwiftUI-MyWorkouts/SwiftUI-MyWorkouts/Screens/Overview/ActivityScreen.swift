import SharedKit
import SwiftUI

// Вкладка «Активность» экрана обзора (паритет ActivityScreen.kt): карточка
// серии тренировок с градиентом + пикер периода + хитмап-сетка
// «день × неделя». В состоянии Lost вместо карточки — строка
// «Рекорд серии: N дней».

// MARK: - Цвета темы (паритет Color.kt: heatmap-зелёные и оранж серии)

/// Уровни 1..4 хитмапа: от светлого к тёмному (паритет HeatmapLevel1..4).
/// Не private: легенда хитмапа — соседний файл `LegendRowView.swift`.
let heatmapGreens: [Color] = [
    Color(red: 0x81 / 255, green: 0xC7 / 255, blue: 0x84 / 255),
    Color(red: 0x4C / 255, green: 0xAF / 255, blue: 0x50 / 255),
    Color(red: 0x2E / 255, green: 0x7D / 255, blue: 0x32 / 255),
    Color(red: 0x1B / 255, green: 0x5E / 255, blue: 0x20 / 255)
]

// Дата календарного дня в UTC — общий хелпер `windowDate` из
// Utilities/DurationFormatter.swift (общий с окнами статистики).

// MARK: - Вкладка «Активность»

/// Вкладка «Активность»: карточка серии, пикер периода и карточка
/// с хитмап-сеткой (паритет ActivityScreen).
struct ActivityScreen: View {
    let state: ActivityUiState
    var onPeriodChange: (ActivityPeriod) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                streakSectionView
                if state.visiblePeriods.count >= 2 {
                    Picker(
                        String(localized: .overviewTabActivity),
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
                } else {
                    Text(monthsHeader)
                        .font(.title3)
                        .fontWeight(.bold)
                }
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .trailing, spacing: 4) {
                        ForEach(weekdayLabels.indices, id: \.self) { index in
                            Text(weekdayLabels[index])
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                                .frame(height: 12)
                        }
                    }
                    .padding(.top, 16)
                    HeatmapCardView(heatmap: state.heatmap)
                }
                LegendRowView()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    // MARK: - Карточка серии (паритет StreakCard/StreakRecordRow)

    /// Подпись рекорда «Рекорд серии: N дней» — общая для строки Lost
    /// и подписи на карточке (паритет recordLabel).
    private var recordLabel: String {
        let days = String(localized: .overviewStreakDays(Int(state.recordStreakDays)))
        return "\(String(localized: .overviewStreakRecord)) \(days)"
    }

    // MARK: - Шапка месяцев (паритет MonthsHeader, один видимый период)

    /// Уникальные месяцы записей из хитмапа по возрастанию — чистая
    /// функция для unit-тестов (паритет StatsWindowFormatter: андроид
    /// покрывает шапку androidTest'ами, здесь — Swift Testing).
    private var monthsHeader: String {
        OverviewFormatting.formatMonthsHeader(
            heatmap: heatmap,
            separator: String(localized: .overviewMonthsSeparator),
            locale: .current
        )
    }

    /// Подписи дней недели слева от хитмапа: локализованные сокращения ICU
    /// на каждую строку сетки, порядок — с понедельника (паритет
    /// WeekdayLabels).
    private var weekdayLabels: [String] {
        let calendar = Calendar.current
        let symbols = calendar.veryShortWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    /// Хитмап состояния — доступ monthsHeader'у из вычисляемого свойства.
    private var heatmap: [HeatmapDayData] {
        state.heatmap
    }
}

// MARK: - Фрагменты верстки

private extension ActivityScreen {
    @ViewBuilder
    var streakSectionView: some View {
        if state.streakState == .lost {
            // Карточка серии не рисуется: строка рекорда только при
            // осмысленном значении (record > 1), иначе место пустое.
            if state.recordStreakDays > 1 {
                Text(recordLabel)
                    .font(.body)
                    .padding(.top, 8)
            }
        } else {
            StreakCardView(
                streakDays: state.streakDays,
                recordStreakDays: state.recordStreakDays,
                state: state.streakState
            )
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru; одно состояние — одно превью)

private struct ActivityScreenPreviewContainer: View {
    let state: ActivityUiState

    var body: some View {
        ActivityScreen(state: state)
    }
}

private func activeStreakState(
    period: ActivityPeriod,
    visiblePeriods: [ActivityPeriod] = ActivityPeriod.entries,
    streakDays: Int32 = 14,
    recordStreakDays: Int32 = 21,
    streakState: StreakCardState = .active,
    heatmap: [HeatmapDayData]? = nil
) -> ActivityUiState {
    ActivityUiState(
        streakDays: streakDays,
        recordStreakDays: recordStreakDays,
        streakState: streakState,
        period: period,
        visiblePeriods: visiblePeriods,
        heatmap: heatmap ?? OverviewDemoData.demoHeatmap(period: period)
    )
}

#Preview("Активность — месяц, серия идёт") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — серия приостановлена: Pending") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month, streakDays: 3, recordStreakDays: 7, streakState: .pending))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — серия прервана: Lost") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month, streakDays: 0, recordStreakDays: 3, streakState: .lost))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — без данных") {
    ActivityScreenPreviewContainer(
        state: activeStreakState(period: .month, streakDays: 0, recordStreakDays: 0, streakState: .lost, heatmap: [])
    )
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — один видимый период, шапка месяцев") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .halfyear, visiblePeriods: [.halfyear]))
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
