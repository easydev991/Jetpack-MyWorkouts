import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `formatStatsWindowLabel` (паритет JVM-тестов
/// StatsWindowFormatterTest.kt ядра): подпись окна «День», диапазон в одном
/// месяце, в разных месяцах одного года и в разных календарных годах.
/// Чистая функция — Room не нужен.
struct StatsWindowLabelTests {
    private let locale = Locale(identifier: "ru")
    private let separator = " – "

    /// Окно с фиксированными границами (LocalDate → интероп SharedKit).
    private func window(
        startYear: Int32, startMonth: Int32, startDay: Int32,
        endYear: Int32, endMonth: Int32, endDay: Int32
    ) -> StatsWindow {
        StatsWindow(
            start: LocalDate(year: startYear, month: startMonth, day: startDay),
            end: LocalDate(year: endYear, month: endMonth, day: endDay)
        )
    }

    @Test("Период «День» — дата дня без диапазона")
    func dayLabelIsSingleDate() {
        let label = formatStatsWindowLabel(
            window: window(startYear: 2024, startMonth: 11, startDay: 6, endYear: 2024, endMonth: 11, endDay: 6),
            period: .day,
            locale: locale,
            separator: separator
        )
        #expect(label == "06.11.2024", "День форматируется как dd.MM.yyyy, получено: \(label)")
    }

    @Test("Обе границы в одном месяце — «6 – 12 ноября»")
    func sameMonthRange() {
        let label = formatStatsWindowLabel(
            window: window(startYear: 2024, startMonth: 11, startDay: 6, endYear: 2024, endMonth: 11, endDay: 12),
            period: .week,
            locale: locale,
            separator: separator
        )
        #expect(label == "6 – 12 ноября", "Начало диапазона — только число, получено: \(label)")
    }

    @Test("Границы в разных месяцах одного года — «29 октября – 4 ноября»")
    func crossMonthRange() {
        let label = formatStatsWindowLabel(
            window: window(startYear: 2024, startMonth: 10, startDay: 29, endYear: 2024, endMonth: 11, endDay: 4),
            period: .week,
            locale: locale,
            separator: separator
        )
        #expect(label == "29 октября – 4 ноября", "Месяц у обеих границ, год опущен, получено: \(label)")
    }

    @Test("Границы в разных годах — год в обеих границах")
    func crossYearRange() {
        let label = formatStatsWindowLabel(
            window: window(startYear: 2023, startMonth: 12, startDay: 25, endYear: 2024, endMonth: 1, endDay: 7),
            period: .week,
            locale: locale,
            separator: separator
        )
        #expect(label == "25 декабря 2023 – 7 января 2024", "Год присутствует в обеих границах, получено: \(label)")
    }
}
