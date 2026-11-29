import Foundation
import SharedKit

/// Форматирование подписей экранов «Обзора» (namespace со static-функциями,
/// паритет DurationFormatter): подпись окна периода статистики и шапка
/// месяцев хитмапа активности. Чистые функции — unit-тесты
/// (StatsWindowLabelTests, MonthsHeaderFormatterTests) вместо
/// androidTest-паритета.
enum OverviewFormatting {
    // MARK: - Подпись дат окна (паритет StatsWindowFormatter.kt)

    private static func windowDateFormatter(_ format: String, locale: Locale) -> DateFormatter {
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
    static func formatStatsWindowLabel(
        window: StatsWindow,
        period: StatsPeriod,
        locale: Locale,
        separator: String
    ) -> String {
        let start = window.start
        let end = window.end
        if period == .day {
            return windowDateFormatter("dd.MM.yyyy", locale: locale).string(from: KotlinDates.windowDate(start))
        }
        let yearsDiffer = start.year != end.year
        let startLabel: String = if start.month.number == end.month.number, !yearsDiffer {
            String(start.day)
        } else {
            windowDateFormatter(
                yearsDiffer ? "d MMMM yyyy" : "d MMMM",
                locale: locale
            ).string(from: KotlinDates.windowDate(start))
        }
        let endLabel = windowDateFormatter(
            yearsDiffer ? "d MMMM yyyy" : "d MMMM",
            locale: locale
        ).string(from: KotlinDates.windowDate(end))
        return startLabel + separator + endLabel
    }

    // MARK: - Шапка месяцев хитмапа (паритет MonthsHeader)

    /// Уникальные месяцы записей из хитмапа по возрастанию: дедуп по
    /// году+месяцу (паритет Android YearMonth.distinct(), не по дню
    /// записи), standalone-названия ICU по локали, первая буква каждого —
    /// заглавная, порядок хитмапа сохраняется.
    static func formatMonthsHeader(
        heatmap: [HeatmapDayData],
        separator: String,
        locale: Locale
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        formatter.dateFormat = "LLLL"
        let calendar = Calendar.current
        var seen: Set<Int> = []
        var names: [String] = []
        for day in heatmap where day.count > 0 {
            let date = KotlinDates.windowDate(day.date)
            let comps = calendar.dateComponents([.year, .month], from: date)
            guard let year = comps.year, let month = comps.month,
                  seen.insert(year * 100 + month).inserted else { continue }
            let name = formatter.string(from: date)
            names.append(name.prefix(1).uppercased() + name.dropFirst())
        }
        return names.joined(separator: separator)
    }
}
