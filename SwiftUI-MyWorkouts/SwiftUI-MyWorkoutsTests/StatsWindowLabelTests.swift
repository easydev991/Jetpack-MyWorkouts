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

    /// Окно с фиксированными границами (год, месяц, день → интероп SharedKit).
    private func window(
        _ start: (year: Int32, month: Int32, day: Int32),
        _ end: (year: Int32, month: Int32, day: Int32)
    ) -> StatsWindow {
        StatsWindow(
            start: LocalDate(year: start.year, month: start.month, day: start.day),
            end: LocalDate(year: end.year, month: end.month, day: end.day)
        )
    }

    @Test("Период «День» — дата дня без диапазона")
    func dayLabelIsSingleDate() {
        let label = OverviewFormatting.formatStatsWindowLabel(
            window: window((2024, 11, 6), (2024, 11, 6)),
            period: .day,
            locale: locale,
            separator: separator
        )
        #expect(label == "06.11.2024", "День форматируется как dd.MM.yyyy, получено: \(label)")
    }

    @Test("Обе границы в одном месяце — «6 – 12 ноября»")
    func sameMonthRange() {
        let label = OverviewFormatting.formatStatsWindowLabel(
            window: window((2024, 11, 6), (2024, 11, 12)),
            period: .week,
            locale: locale,
            separator: separator
        )
        #expect(label == "6 – 12 ноября", "Начало диапазона — только число, получено: \(label)")
    }

    @Test("Границы в разных месяцах одного года — «29 октября – 4 ноября»")
    func crossMonthRange() {
        let label = OverviewFormatting.formatStatsWindowLabel(
            window: window((2024, 10, 29), (2024, 11, 4)),
            period: .week,
            locale: locale,
            separator: separator
        )
        #expect(label == "29 октября – 4 ноября", "Месяц у обеих границ, год опущен, получено: \(label)")
    }

    @Test("Границы в разных годах — год в обеих границах")
    func crossYearRange() {
        let label = OverviewFormatting.formatStatsWindowLabel(
            window: window((2023, 12, 25), (2024, 1, 7)),
            period: .week,
            locale: locale,
            separator: separator
        )
        #expect(label == "25 декабря 2023 – 7 января 2024", "Год присутствует в обеих границах, получено: \(label)")
    }
}
