import Foundation
import SharedKit

/// Календарные даты поверх Kotlin-типов (namespace со static-функциями,
/// паритет DurationFormatter): «сегодня» и конвертация LocalDate ↔ Date.
enum KotlinDates {
    /// Календарный день «сегодня» в системной зоне — Swift-эквивалент
    /// `Clock.System.todayIn(TimeZone.currentSystemDefault())`: объект
    /// `Clock.System` в ObjC-заголовке SharedKit не экспортирован, поэтому
    /// today собирается через Instant → LocalDateTime (паритет семантики,
    /// design D3).
    static func todayLocalDate() -> LocalDate {
        let instant = KotlinInstant.companion.fromEpochMilliseconds(
            epochMilliseconds: Int64(Date().timeIntervalSince1970 * 1000)
        )
        return instant.toLocalDateTime(timeZone: TimeZone.companion.currentSystemDefault()).date
    }

    /// Дата календарного дня в UTC (LocalDate ↔ Date — граница без зоны) —
    /// единый хелпер экранов обзора (подписи окон статистики, хитмап активности).
    static func windowDate(_ date: LocalDate) -> Date {
        Date(timeIntervalSince1970: Double(date.toEpochDays()) * 86400)
    }
}
