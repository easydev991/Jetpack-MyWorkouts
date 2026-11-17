import SharedKit
import SwiftUI
import UIKit

/*
 * Вкладка «Статистика» экрана обзора (паритет StatsScreen.kt, портрет):
 * фиксированный блок «пикер периода + подпись дат окна», пейджер окон
 * периода; страница окна — донат по категориям, легенда с drill-down
 * в упражнения и список записей категории. Пустое окно — серый донат
 * и подсказка «Нет тренировок за выбранный период».
 */

// MARK: - Чистые хелперы страницы

/// Максимальное смещение листалки (add-stats-period-pager, design D2):
/// максимум ключей карты агрегатов (ключи 0..maxOffset без дыр); пустая
/// карта — 0, единственное актуальное окно.
private func maxStatsOffset(_ state: StatsUiState) -> Int {
    state.statsByOffset.keys.max() ?? 0
}

/// Агрегаты окна [offset] из карты: отсутствующий ключ и пустая карта —
/// пустая страница (паритет statsOf, чтение без force-unwrap).
private func statsOf(_ state: StatsUiState, offset: Int) -> CategoryStatsResult {
    state.statsByOffset[offset]
        ?? CategoryStatsResult(categoryTotals: [], exerciseTotals: [:], drillGroups: [:])
}

/// SwiftUI-цвет из ARGB-модели категории (у цветов каталога alpha 0xFF).
private func categoryArgbColor(_ argb: Int32) -> Color {
    let bits = UInt32(bitPattern: argb)
    return Color(
        red: Double((bits >> 16) & 0xFF) / 255,
        green: Double((bits >> 8) & 0xFF) / 255,
        blue: Double(bits & 0xFF) / 255
    )
}

/// Цвет категории из модели (`colorArgb`); отсутствующее в каталоге имя —
/// нейтральный цвет темы (паритет categoryColor StatsScreen.kt).
private func categoryColor(name: String, colors: [String: Int32], neutral: Color) -> Color {
    guard let argb = colors[name] else { return neutral }
    return categoryArgbColor(argb)
}

/// Дельты светлоты долей упражнений: чередуем светлее/темнее для контраста
/// соседних долей (паритет shadeDeltas макета).
private let shadeDeltas: [Int] = [0, 32, -28, 45, -40]

private func shadeDelta(index: Int) -> Int {
    shadeDeltas[min(index, shadeDeltas.count - 1)]
}

/// Оттенок цвета категории: сдвиг светлоты в HSL, hue и saturation
/// сохраняются (паритет shade StatsScreen.kt — ColorUtils.colorToHSL /
/// HSLToColor).
private func shade(_ color: Color, deltaL: Int) -> Color {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let maxComponent = max(red, green, blue)
    let minComponent = min(red, green, blue)
    let luminance = (maxComponent + minComponent) / 2
    var hue: CGFloat = 0
    var saturation: CGFloat = 0
    if maxComponent != minComponent {
        let delta = maxComponent - minComponent
        saturation = delta / (1 - abs(2 * luminance - 1))
        if maxComponent == red {
            hue = (green - blue) / delta
        } else if maxComponent == green {
            hue = (blue - red) / delta + 2
        } else {
            hue = (red - green) / delta + 4
        }
        hue = (hue * 60).truncatingRemainder(dividingBy: 360)
        if hue < 0 {
            hue += 360
        }
    }
    let shifted = min(max(luminance + CGFloat(deltaL) / 100, 0.08), 0.92)
    let rgb = hslToRgb(hue: hue, saturation: saturation, luminance: shifted)
    return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
}

/// HSL → RGB (компоненты 0...1).
private func hslToRgb(hue: CGFloat, saturation: CGFloat, luminance: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
    if saturation == 0 {
        return (luminance, luminance, luminance)
    }
    let chroma = (1 - abs(2 * luminance - 1)) * saturation
    let hueSector = hue / 60
    let secondary = chroma * (1 - abs(hueSector.truncatingRemainder(dividingBy: 2) - 1))
    var (red, green, blue): (CGFloat, CGFloat, CGFloat)
    switch Int(hueSector) % 6 {
    case 0: (red, green, blue) = (chroma, secondary, 0)
    case 1: (red, green, blue) = (secondary, chroma, 0)
    case 2: (red, green, blue) = (0, chroma, secondary)
    case 3: (red, green, blue) = (0, secondary, chroma)
    case 4: (red, green, blue) = (secondary, 0, chroma)
    default: (red, green, blue) = (chroma, 0, secondary)
    }
    let offset = luminance - chroma / 2
    return (red + offset, green + offset, blue + offset)
}

// MARK: - Подпись дат окна (паритет StatsWindowFormatter.kt)

/// Дата календарного дня в UTC (LocalDate ↔ Date — граница без зоны).
private func windowDate(_ date: LocalDate) -> Date {
    Date(timeIntervalSince1970: Double(date.toEpochDays()) * 86400)
}

private func windowDateFormatter(_ format: String, locale: Locale) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    formatter.dateFormat = format
    return formatter
}

/// Подпись дат окна периода (паритет formatStatsWindowLabel): «День» —
/// дата дня `dd.MM.yyyy`; остальные — диапазон: обе границы в одном месяце
/// и году — «6 – 12 ноября» (первая граница — только число), в разных
/// месяцах одного года — «29 октября – 4 ноября», в разных календарных
/// годах — год в обеих границах.
func formatStatsWindowLabel(
    window: StatsWindow,
    period: StatsPeriod,
    locale: Locale,
    separator: String
) -> String {
    let start = window.start
    let end = window.end
    if period == .day {
        return windowDateFormatter("dd.MM.yyyy", locale: locale).string(from: windowDate(start))
    }
    let yearsDiffer = start.year != end.year
    let startLabel: String = if start.month.number == end.month.number, !yearsDiffer {
        String(start.day)
    } else {
        windowDateFormatter(
            yearsDiffer ? "d MMMM yyyy" : "d MMMM",
            locale: locale
        ).string(from: windowDate(start))
    }
    let endLabel = windowDateFormatter(
        yearsDiffer ? "d MMMM yyyy" : "d MMMM",
        locale: locale
    ).string(from: windowDate(end))
    return startLabel + separator + endLabel
}

// MARK: - Донат

/// Донат: секторы без зазоров, начиная с 12 часов; центр пустой
/// (паритет DonutChart, Canvas-рисование).
private struct DonutChartView: View {
    struct Slice: Equatable {
        let color: Color
        let sets: Int32
    }

    let slices: [Slice]
    var diameter: CGFloat = 200

    var body: some View {
        Canvas { context, canvasSize in
            let totalSets = max(slices.reduce(Int32(0)) { $0 + $1.sets }, 1)
            let stroke = CGFloat(24)
            let radius = min(canvasSize.width, canvasSize.height) / 2 - stroke / 2
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            var startAngle = -90.0
            for slice in slices {
                let sweep = Double(slice.sets) / Double(totalSets) * 360
                var path = Path()
                path.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(startAngle),
                    endAngle: .degrees(startAngle + sweep),
                    clockwise: false
                )
                context.stroke(path, with: .color(slice.color), lineWidth: stroke)
                startAngle += sweep
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

// MARK: - Легенда

/// Строка легенды: значение уже готовым текстом (паритет StatsLegendRow).
private struct StatsLegendRow {
    let label: String
    let valueText: String
    let color: Color
    /// Имя категории для drill-down; `nil` у строк упражнений (некликабельны).
    let category: String?
}

/// Процент строки легенды от базы её уровня — расчёт в ядре (percentOf),
/// формат — ресурсом по локали (ru «N %», en «N%»).
private func percentText(totalSets: Int32, baseSets: Int32) -> String {
    let percent = ComputeCategoryStatsKt.percentOf(totalSets: totalSets, baseSets: baseSets)
    return String(format: NSLocalizedString("overview_legend_percent", comment: ""), Int(percent))
}

/// Секторы доната: обзор — по категориям (цвет `colorArgb` из модели),
/// drill-down — по упражнениям (оттенки цвета категории). Доля — по сумме
/// подходов (паритет donutSlices).
private func donutSlices(
    _ page: CategoryStatsResult,
    _ selected: String?,
    colors: [String: Int32],
    neutral: Color
) -> [DonutChartView.Slice] {
    if selected == nil {
        return page.categoryTotals.map { total in
            DonutChartView.Slice(
                color: categoryColor(name: total.category, colors: colors, neutral: neutral),
                sets: total.totalSets
            )
        }
    }
    let drillBase = categoryColor(name: selected ?? "", colors: colors, neutral: neutral)
    return (page.exerciseTotals[selected ?? ""] ?? []).enumerated().map { index, total in
        DonutChartView.Slice(
            color: shade(drillBase, deltaL: shadeDelta(index: index)),
            sets: total.totalSets
        )
    }
}

/// Строки легенды: категории (кликабельны) или упражнения drill-down.
/// Значение — процент от суммы подходов отображаемых строк уровня
/// (паритет legendItems).
private func legendItems(
    _ page: CategoryStatsResult,
    _ selected: String?,
    colors: [String: Int32],
    neutral: Color
) -> [StatsLegendRow] {
    if selected == nil {
        let base = page.categoryTotals.reduce(Int32(0)) { $0 + $1.totalSets }
        return page.categoryTotals.map { total in
            StatsLegendRow(
                label: categoryLabel(total.category),
                valueText: percentText(totalSets: total.totalSets, baseSets: base),
                color: categoryColor(name: total.category, colors: colors, neutral: neutral),
                category: total.category
            )
        }
    }
    let totals = page.exerciseTotals[selected ?? ""] ?? []
    let base = totals.reduce(Int32(0)) { $0 + $1.totalSets }
    let drillBase = categoryColor(name: selected ?? "", colors: colors, neutral: neutral)
    return totals.enumerated().map { index, total in
        StatsLegendRow(
            label: total.exerciseName,
            valueText: percentText(totalSets: total.totalSets, baseSets: base),
            color: shade(drillBase, deltaL: shadeDelta(index: index)),
            category: nil
        )
    }
}

/// Содержимое строки легенды: образец цвета, название, жирное значение
/// справа (паритет LegendItemContent).
private struct LegendItemContent: View {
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

/// Легенда: в обзоре — строки категорий по отдельности (тап открывает
/// drill-down), в drill-down — сверху кнопка «Категории» и одна карточка
/// со строками упражнений (паритет LegendSection).
private struct LegendSection: View {
    let items: [StatsLegendRow]
    var onCategoryClick: (String?) -> Void

    private var isDrillDown: Bool {
        items.first?.category == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isDrillDown {
                Button(action: { onCategoryClick(nil) }) {
                    Label(
                        String(localized: "overview_back_to_categories"),
                        systemImage: "chevron.backward"
                    )
                }
                .buttonStyle(.bordered)
                legendCard(items)
            } else {
                ForEach(items.indices, id: \.self) { index in
                    Button(action: { items[index].category.map { onCategoryClick($0) } }) {
                        legendRow(items[index])
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Карточка drill-down: строки упражнений с разделителями.
    private func legendCard(_ rows: [StatsLegendRow]) -> some View {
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
    private func legendRow(_ row: StatsLegendRow) -> some View {
        LegendItemContent(item: row)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Записи drill-down

/// Строка записи drill-down: «название — значение», ниже доп. вес и
/// комментарий при наличии (паритет DrillEntryRow, образец — строка записи
/// главного экрана).
private struct DrillEntryRow: View {
    let entry: EntryWithExercise
    let separator: String

    /// «подходы × повторы» для REPS, «подходы × длительность» для TIME.
    private var valueText: String {
        if let reps = entry.reps?.intValue {
            return EntryValueFormatter.formatEntryValue(
                sets: entry.sets,
                value: String(reps),
                separator: separator
            )
        }
        let duration = DurationFormatter.formatDurationLocalized(Int32(entry.durationSec?.intValue ?? 0))
        return EntryValueFormatter.formatEntryValue(
            sets: entry.sets,
            value: duration,
            separator: separator
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Text(entry.exerciseName)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer(minLength: 12)
                Text(valueText)
                    .font(.body)
                    .fontWeight(.medium)
                    .multilineTextAlignment(.trailing)
            }
            if let weightKg = entry.weightKg?.doubleValue, weightKg > 0 {
                HStack {
                    Text(String(localized: "entry_list_weight_label"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(
                        format: String(localized: "entry_list_weight_value"),
                        EntryValueFormatter.formatWeightKg(weightKg)
                    ))
                    .font(.subheadline)
                }
            }
            if let comment = entry.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Записи drill-down: заголовки секций дат («Сегодня» для текущего дня —
/// sectionDateLabel даёт nil) и строки записей; ключи строк — id записи
/// (паритет drillItems).
private struct DrillEntriesList: View {
    let groups: [DrillDateGroup]
    let today: LocalDate
    let separator: String

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 8) {
            ForEach(groups, id: \.date) { group in
                SectionHeaderView(title: sectionTitle(group.date))
                ForEach(group.entries, id: \.id) { entry in
                    DrillEntryRow(entry: entry, separator: separator)
                }
            }
        }
    }

    /// Правило формата дат секций главного экрана; «Сегодня» — для текущего
    /// дня (sectionDateLabel возвращает nil).
    private func sectionTitle(_ date: LocalDate) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let currentYearFormatter = DateFormatter()
        currentYearFormatter.dateFormat = "EEE, d MMM"
        let archiveFormatter = DateFormatter()
        archiveFormatter.dateFormat = "EEE, dd.MM.yyyy"
        return sectionDateLabel(
            date: windowDate(date),
            today: windowDate(today),
            calendar: calendar,
            yesterdayLabel: String(localized: "entry_section_yesterday"),
            currentYearFormatter: currentYearFormatter,
            archiveFormatter: archiveFormatter
        ) ?? String(localized: "entry_section_today")
    }
}

// MARK: - Страница окна пагера

/// Страница окна пагера: донат и легенда (или подсказка пустого окна),
/// записи drill-down ленивым списком. Drill-down применяется только на
/// странице текущего окна: во время свайпа соседняя страница показывает
/// обзор (паритет StatsPortraitPage).
private struct StatsWindowPage: View {
    let state: StatsUiState
    let pageOffset: Int
    var onCategoryClick: (String?) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let page = statsOf(state, offset: pageOffset)
        let selected = pageOffset == state.windowOffset ? state.selected : nil
        let showDrill = !page.drillGroups.isEmpty && selected != nil
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if page.drillGroups.isEmpty {
                    DonutChartView(slices: [emptyDonutColor.toSlice()])
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(String(localized: "overview_stats_empty"))
                    Text(String(localized: "overview_stats_empty"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    DonutChartView(slices: donutSlices(page, selected, colors: state.categoryColors, neutral: neutralColor))
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                    LegendSection(
                        items: legendItems(page, selected, colors: state.categoryColors, neutral: neutralColor),
                        onCategoryClick: onCategoryClick
                    )
                }
                if showDrill {
                    DrillEntriesList(
                        groups: page.drillGroups[selected ?? ""] ?? [],
                        today: todayLocalDate(),
                        separator: String(localized: "entry_value_separator")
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

    /// Донат пустого окна: один нейтральный сектор — виден в обеих темах.
    private var emptyDonutColor: Color {
        colorScheme == .dark ? Color(.systemGray) : Color(.systemGray4)
    }
}

private extension Color {
    /// Один сектор на весь круг — заглушка серого доната.
    func toSlice() -> DonutChartView.Slice {
        DonutChartView.Slice(color: self, sets: 1)
    }
}

// MARK: - Вкладка «Статистика»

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
        let maxOffset = maxStatsOffset(state)
        VStack(spacing: 6) {
            if state.visiblePeriods.count >= 2 {
                Picker(
                    String(localized: "overview_title"),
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
        }
    }

    /// Подпись дат окна состояния (паритет statsWindowLabelResource).
    private var statsWindowLabel: String {
        formatStatsWindowLabel(
            window: state.window,
            period: state.period,
            locale: .current,
            separator: NSLocalizedString("overview_months_separator", comment: "")
        )
    }
}

// MARK: - Ключи названий периодов (паритет DomainEnumLabels.kt)

private extension StatsPeriod {
    /// Ключ названия периода «Статистики».
    var labelKey: String {
        switch self {
        case .day: "overview_period_day"
        case .week: "overview_period_week"
        case .month: "overview_period_month"
        default: "overview_period_year"
        }
    }
}

// MARK: - Демо-данные превью (паритет demoStatsState)

/// Демо-состояние «Статистики» для превью: доли категорий по подходам,
/// суммы упражнений и записи drill-down — донат, легенда и списки рендерятся
/// как в рантайме; ключи карты 0..windowOffset без дыр (контракт D2).
/// Internal — переиспользуется превью контейнера OverviewScreen.
func demoStatsState(
    period: StatsPeriod,
    selected: String? = nil,
    visiblePeriods: [StatsPeriod] = StatsPeriod.entries,
    windowOffset: Int = 0
) -> StatsUiState {
    let today = todayLocalDate()
    let dayMillis = { (date: LocalDate) in Int64(date.toEpochDays()) * 86_400_000 }
    let colors = StandardCategoriesKt.standardCategories.reduce(into: [:]) { result, category in
        result[category.name] = category.colorArgb
    }
    let demoTotals: [CategoryTotal] = [
        CategoryTotal(category: "PUSH", totalSets: 6),
        CategoryTotal(category: "CORE", totalSets: 5),
        CategoryTotal(category: "PULL", totalSets: 4),
        CategoryTotal(category: "CARDIO", totalSets: 2)
    ]
    let demoExerciseTotals: [String: [ExerciseTotal]] = [
        "PUSH": [
            ExerciseTotal(exerciseName: "Отжимания", totalSets: 3),
            ExerciseTotal(exerciseName: "Отжимания на брусьях", totalSets: 3)
        ],
        "CORE": [
            ExerciseTotal(exerciseName: "Скручивания", totalSets: 3),
            ExerciseTotal(exerciseName: "Планка", totalSets: 2)
        ],
        "PULL": [ExerciseTotal(exerciseName: "Подтягивания", totalSets: 4)],
        "CARDIO": [ExerciseTotal(exerciseName: "Бег", totalSets: 2)]
    ]
    let demoDrillGroups: [String: [DrillDateGroup]] = [
        "PUSH": [
            DrillDateGroup(
                date: today,
                entries: [demoEntry(id: 1, name: "Отжимания", category: "PUSH", sets: 3, reps: 15, dayMillis: dayMillis(today))]
            ),
            DrillDateGroup(
                date: today.minus(value: 1, unit: DateTimeUnit.companion.DAY),
                entries: [demoEntry(id: 2, name: "Отжимания на брусьях", category: "PUSH", sets: 3, reps: 10, dayMillis: dayMillis(today) - 86_400_000)]
            )
        ],
        "PULL": [
            DrillDateGroup(
                date: today,
                entries: [demoEntry(id: 3, name: "Подтягивания", category: "PULL", sets: 4, reps: 10, dayMillis: dayMillis(today))]
            )
        ],
        "CORE": [
            DrillDateGroup(
                date: today,
                entries: [
                    demoEntry(id: 4, name: "Скручивания", category: "CORE", sets: 3, reps: 12, dayMillis: dayMillis(today)),
                    demoEntry(id: 5, name: "Планка", category: "CORE", sets: 2, reps: nil, durationSec: 90, dayMillis: dayMillis(today))
                ]
            )
        ],
        "CARDIO": [
            DrillDateGroup(
                date: today,
                entries: [demoEntry(id: 6, name: "Бег", category: "CARDIO", sets: 2, reps: nil, durationSec: 1800, dayMillis: dayMillis(today))]
            )
        ]
    ]
    return StatsUiState(
        period: period,
        visiblePeriods: visiblePeriods,
        windowOffset: windowOffset,
        window: period.window(today: today, offset: Int32(windowOffset)),
        selected: selected,
        statsByOffset: (0 ... windowOffset).reduce(into: [:]) { result, offset in
            result[offset] = offset == windowOffset
                ? CategoryStatsResult(
                    categoryTotals: demoTotals,
                    exerciseTotals: demoExerciseTotals,
                    drillGroups: demoDrillGroups
                )
                : CategoryStatsResult(categoryTotals: [], exerciseTotals: [:], drillGroups: [:])
        },
        categoryColors: colors
    )
}

/// Демо-запись drill-down: REPS при [reps], иначе TIME по [durationSec].
private func demoEntry(
    id: Int64,
    name: String,
    category: String,
    sets: Int32,
    reps: Int32?,
    durationSec: Int32? = nil,
    dayMillis: Int64
) -> EntryWithExercise {
    EntryWithExercise(
        id: id,
        exerciseId: id,
        exerciseName: name,
        iconNumber: nil,
        category: category,
        measuredBy: reps != nil ? ExerciseMeasuredBy.reps : ExerciseMeasuredBy.time,
        exerciseComment: nil,
        sets: sets,
        reps: reps.map { KotlinInt(int: $0) },
        durationSec: durationSec.map { KotlinInt(int: $0) },
        weightKg: nil,
        comment: nil,
        date: dayMillis
    )
}

// MARK: - Превью (светлая + тёмная, locale ru; одно состояние — одно превью)

private struct StatsScreenPreviewContainer: View {
    let state: StatsUiState

    var body: some View {
        StatsScreen(state: state)
    }
}

#Preview("Статистика — неделя с данными (светлая)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .week))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — неделя с данными (тёмная)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .week))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — пустое окно (светлая)") {
    StatsScreenPreviewContainer(state: StatsUiState(period: .week))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — пустое окно (тёмная)") {
    StatsScreenPreviewContainer(state: StatsUiState(period: .week))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — drill-down PUSH (светлая)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .week, selected: "PUSH"))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — drill-down PUSH (тёмная)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .week, selected: "PUSH"))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — прошлое окно недели (светлая)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .week, windowOffset: 1))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — прошлое окно недели (тёмная)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .week, windowOffset: 1))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — один видимый период, пикер скрыт (светлая)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .month, visiblePeriods: [.month]))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Статистика — один видимый период, пикер скрыт (тёмная)") {
    StatsScreenPreviewContainer(state: demoStatsState(period: .month, visiblePeriods: [.month]))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
