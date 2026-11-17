import SharedKit
import SwiftUI

/*
 * Вкладка «Активность» экрана обзора (паритет ActivityScreen.kt): карточка
 * серии тренировок с градиентом + пикер периода + хитмап-сетка
 * «день × неделя». В состоянии Lost вместо карточки — строка
 * «Рекорд серии: N дней».
 */

// MARK: - Цвета темы (паритет Color.kt: heatmap-зелёные и оранж серии)

/// Уровни 1..4 хитмапа: от светлого к тёмному (паритет HeatmapLevel1..4).
private let heatmapGreens: [Color] = [
    Color(red: 0x81 / 255, green: 0xC7 / 255, blue: 0x84 / 255),
    Color(red: 0x4C / 255, green: 0xAF / 255, blue: 0x50 / 255),
    Color(red: 0x2E / 255, green: 0x7D / 255, blue: 0x32 / 255),
    Color(red: 0x1B / 255, green: 0x5E / 255, blue: 0x20 / 255)
]

/// Градиент карточки серии (паритет StreakOrangeStart/StreakOrangeEnd).
private let streakOrangeStart = Color(red: 1, green: 0x57 / 255, blue: 0x22 / 255)
private let streakOrangeEnd = Color(red: 1, green: 0x98 / 255, blue: 0)

/// Дата календарного дня в UTC (LocalDate ↔ Date — граница без зоны).
private func windowDate(_ date: LocalDate) -> Date {
    Date(timeIntervalSince1970: Double(date.toEpochDays()) * 86400)
}

// MARK: - Вкладка «Активность»

/// Вкладка «Активность»: карточка серии, пикер периода и карточка
/// с хитмап-сеткой (паритет ActivityScreen).
struct ActivityScreen: View {
    let state: ActivityUiState
    var onPeriodChange: (ActivityPeriod) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                streakSection
                if state.visiblePeriods.count >= 2 {
                    Picker(
                        String(localized: "overview_tab_activity"),
                        selection: Binding(
                            get: { state.period },
                            set: onPeriodChange
                        )
                    ) {
                        ForEach(state.visiblePeriods, id: \.name) { period in
                            Text(NSLocalizedString(period.labelKey, comment: "")).tag(period)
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

    @ViewBuilder
    private var streakSection: some View {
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

    /// Подпись рекорда «Рекорд серии: N дней» — общая для строки Lost
    /// и подписи на карточке (паритет recordLabel).
    private var recordLabel: String {
        let days = String.localizedStringWithFormat(
            NSLocalizedString("overview_streak_days", comment: ""),
            state.recordStreakDays
        )
        return "\(String(localized: "overview_streak_record")) \(days)"
    }

    // MARK: - Шапка месяцев (паритет MonthsHeader, один видимый период)

    /// Уникальные месяцы записей из хитмапа по возрастанию, standalone-
    /// названия ICU по локали, первая буква каждого — заглавная.
    private var monthsHeader: String {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        formatter.dateFormat = "LLLL"
        let separator = NSLocalizedString("overview_months_separator", comment: "")
        var seen: Set<Int64> = []
        return heatmap
            .filter { $0.count > 0 }
            .compactMap { day -> String? in
                let epochDays = day.date.toEpochDays()
                guard seen.insert(epochDays).inserted else { return nil }
                let name = formatter.string(from: windowDate(day.date))
                return name.prefix(1).uppercased() + name.dropFirst()
            }
            .joined(separator: separator)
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

// MARK: - Карточка серии

/// Карточка серии: иконка огня слева, справа — «N дней подряд» крупно
/// и «Рекорд серии: N дней» мелко (показывается, только когда текущая
/// серия меньше рекордной). В Pending фон приглушается полупрозрачным
/// оранжевым, огонёк бледнее, текст — тёмный (паритет StreakCard).
private struct StreakCardView: View {
    let streakDays: Int32
    let recordStreakDays: Int32
    let state: StreakCardState

    private var isPending: Bool {
        state == .pending
    }

    var body: some View {
        HStack(spacing: 14) {
            Text("🔥")
                .font(.system(size: 28))
                .opacity(isPending ? 0.3 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(isPending ? Color.secondary : Color.white)
                if streakDays < recordStreakDays {
                    Text(recordLabel)
                        .font(.footnote)
                        .foregroundStyle(isPending ? Color.secondary : Color.white.opacity(0.9))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: isPending
                    ? [streakOrangeStart.opacity(0.28), streakOrangeEnd.opacity(0.18)]
                    : [streakOrangeStart, streakOrangeEnd],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    /// Один день — «1 день», иначе — «N дней подряд» (паритет выбора
    /// plurals).
    private var title: String {
        let key = streakDays == 1 ? "overview_streak_days" : "overview_streak_days_in_a_row"
        return String.localizedStringWithFormat(
            NSLocalizedString(key, comment: ""),
            streakDays
        )
    }

    private var recordLabel: String {
        let days = String.localizedStringWithFormat(
            NSLocalizedString("overview_streak_days", comment: ""),
            recordStreakDays
        )
        return "\(String(localized: "overview_streak_record")) \(days)"
    }
}

// MARK: - Хитмап

/// Карточка хитмапа: сетка «7 дней в высоту, недели в ширину» из квадратов
/// 12pt со скруглением 3pt; уровень дня 0 — пустая ячейка, 1..4 — оттенки
/// зелёного. На «Год» сетка шире экрана — скроллится горизонтально внутри
/// карточки, подписи дней слева и легенда снизу остаются на месте
/// (паритет HeatmapCard).
private struct HeatmapCardView: View {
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
            NSLocalizedString("a11y_activity_heatmap", comment: ""),
            activeDays
        )
    }
}

// MARK: - Легенда хитмапа

/// Мини-легенда: «Меньше» + пять образцов + «Больше», прижаты вправо.
/// Шкала — та же, что у ячеек сетки (паритет LegendRow).
private struct LegendRowView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            Text(String(localized: "activity_less"))
                .font(.footnote)
                .foregroundStyle(.secondary)
            swatches
            Text(String(localized: "activity_more"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var palette: [Color] {
        colorScheme == .dark ? heatmapGreens.reversed() : heatmapGreens
    }

    private var swatches: some View {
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

// MARK: - Ключи названий периодов (паритет DomainEnumLabels.kt)

private extension ActivityPeriod {
    /// Ключ названия периода хитмапа.
    var labelKey: String {
        switch self {
        case .month: "overview_period_month"
        case .quarter: "overview_period_quarter"
        case .halfyear: "overview_period_halfyear"
        default: "overview_period_year"
        }
    }
}

// MARK: - Демо-данные превью (паритет demoHeatmap)

/// Детерминированная волна уровней 0..4, окно заканчивается сегодня
/// (переиспользуется превью контейнера OverviewScreen).
func demoHeatmap(period: ActivityPeriod) -> [HeatmapDayData] {
    let today = todayLocalDate()
    return (0 ..< period.days).map { index in
        let level = Int32((abs(sin(Double(index) * 0.7 + 1.3)) * 5).rounded(.down)).clampedToHeatmapLevel()
        return HeatmapDayData(
            date: today.minus(value: period.days - 1 - index, unit: DateTimeUnit.companion.DAY),
            count: level,
            level: level
        )
    }
}

private extension Int32 {
    /// Уровень хитмапа 0..4.
    func clampedToHeatmapLevel() -> Int32 {
        self < 0 ? 0 : (self > 4 ? 4 : self)
    }
}

// MARK: - Превью (светлая + тёмная, locale ru; одно состояние — одно превью)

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
        heatmap: heatmap ?? demoHeatmap(period: period)
    )
}

#Preview("Активность — месяц, серия идёт (светлая)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — месяц, серия идёт (тёмная)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — серия приостановлена: Pending (светлая)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month, streakDays: 3, recordStreakDays: 7, streakState: .pending))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — серия приостановлена: Pending (тёмная)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month, streakDays: 3, recordStreakDays: 7, streakState: .pending))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — серия прервана: Lost (светлая)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month, streakDays: 0, recordStreakDays: 3, streakState: .lost))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — серия прервана: Lost (тёмная)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .month, streakDays: 0, recordStreakDays: 3, streakState: .lost))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — без данных (светлая)") {
    ActivityScreenPreviewContainer(
        state: activeStreakState(period: .month, streakDays: 0, recordStreakDays: 0, streakState: .lost, heatmap: [])
    )
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — без данных (тёмная)") {
    ActivityScreenPreviewContainer(
        state: activeStreakState(period: .month, streakDays: 0, recordStreakDays: 0, streakState: .lost, heatmap: [])
    )
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — один видимый период, шапка месяцев (светлая)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .halfyear, visiblePeriods: [.halfyear]))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Активность — один видимый период, шапка месяцев (тёмная)") {
    ActivityScreenPreviewContainer(state: activeStreakState(period: .halfyear, visiblePeriods: [.halfyear]))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
