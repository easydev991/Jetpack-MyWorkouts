import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `formatMonthsHeader` (паритет androidTest'ов MonthsHeader
/// в ActivityScreenTest.kt): записи в одном месяце — заголовок без
/// разделителя, в двух месяцах — с разделителем, без записей — пусто.
/// Дедуп по году+месяцу: несколько записей одного месяца дают ОДНО
/// название (регрессия «Ноябрь – Ноябрь – Ноябрь – Ноябрь» capture-прогона).
struct MonthsHeaderFormatterTests {
    private let locale = Locale(identifier: "ru")
    private let separator = " – "

    private func day(_ year: Int32, _ month: Int32, _ day: Int32, count: Int32 = 1) -> HeatmapDayData {
        HeatmapDayData(
            date: LocalDate(year: year, month: month, day: day),
            count: count,
            level: count > 0 ? 2 : 0
        )
    }

    @Test("Несколько записей одного месяца — одно название")
    func singleMonthDeduplicates() {
        let header = OverviewFormatting.formatMonthsHeader(
            heatmap: [
                day(2024, 11, 6),
                day(2024, 11, 12),
                day(2024, 11, 20)
            ],
            separator: separator,
            locale: locale
        )
        #expect(header == "Ноябрь", "Один месяц — без разделителя, получено: \(header)")
    }

    @Test("Записи в двух месяцах — названия через разделитель")
    func twoMonthsJoinWithSeparator() {
        let header = OverviewFormatting.formatMonthsHeader(
            heatmap: [
                day(2024, 11, 26),
                day(2024, 11, 28),
                day(2024, 12, 2)
            ],
            separator: separator,
            locale: locale
        )
        #expect(header == "Ноябрь – Декабрь", "Два месяца — через разделитель, получено: \(header)")
    }

    @Test("Пустые дни (count = 0) не попадают в заголовок")
    func zeroCountDaysIgnored() {
        let header = OverviewFormatting.formatMonthsHeader(
            heatmap: [day(2024, 11, 6, count: 0), day(2024, 11, 7, count: 0)],
            separator: separator,
            locale: locale
        )
        #expect(header == "", "Без записей заголовок пустой, получено: \(header)")
    }
}
