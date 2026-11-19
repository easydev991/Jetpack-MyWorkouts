import Foundation
import SharedKit

/// Форматтеры длительности (паритет `DurationFormatter.kt`): чистые
/// функции без состояния — локализуемые тексты передаются аргументами.
enum DurationFormatter {
    /// Длительность в человекочитаемую строку (паритет `formatDuration`):
    /// нулевые части опускаются («5 сек», «2 мин 30 сек», «1 час»).
    static func formatDuration(
        _ seconds: Int32,
        hoursText: String,
        minutesShort: String,
        secondsShort: String
    ) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        var parts: [String] = []
        if hours > 0 {
            parts.append(hoursText)
        }
        if minutes > 0 {
            parts.append("\(minutes) \(minutesShort)")
        }
        if secs > 0 {
            parts.append("\(secs) \(secondsShort)")
        }
        return parts.joined(separator: " ")
    }

    /// UI-обёртка [formatDuration] (паритет `formatDurationResource`): слово
    /// «час» — plurals-ресурс, минуты/секунды — сокращения из каталога строк.
    static func formatDurationLocalized(_ seconds: Int32) -> String {
        let hours = seconds / 3600
        let hoursText =
            hours > 0
                ? String.localizedStringWithFormat(String(localized: "entry_duration_hours"), Int(hours))
                : ""
        return formatDuration(
            seconds,
            hoursText: hoursText,
            minutesShort: String(localized: "entry_duration_minutes_short"),
            secondsShort: String(localized: "entry_duration_seconds_short")
        )
    }
}

// MARK: - Дата календарного дня (экраны обзора)

/// Дата календарного дня в UTC (LocalDate ↔ Date — граница без зоны) —
/// единый хелпер экранов обзора (подписи окон статистики, хитмап активности).
func windowDate(_ date: LocalDate) -> Date {
    Date(timeIntervalSince1970: Double(date.toEpochDays()) * 86400)
}
