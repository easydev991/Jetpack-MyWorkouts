import SharedKit
import SwiftUI

/// Записи drill-down статистики: заголовки секций дат («Сегодня» для
/// текущего дня — sectionDateLabel даёт nil) и строки записей; ключи
/// строк — id записи (паритет drillItems).
struct DrillEntriesList: View {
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
    /// дня (sectionDateLabel возвращает nil). Форматтеры — общие
    /// статические экземпляры: создание DateFormatter на каждую секцию на
    /// рендер дорого.
    private func sectionTitle(_ date: LocalDate) -> String {
        EntryListFormatting.sectionDateLabel(
            date: KotlinDates.windowDate(date),
            today: KotlinDates.windowDate(today),
            calendar: Self.utcGregorian,
            yesterdayLabel: String(localized: .entrySectionYesterday),
            currentYearFormatter: .shortSectionDate,
            archiveFormatter: .archiveSectionDate
        ) ?? String(localized: .entrySectionToday)
    }

    /// Календарь секций — григорианский в UTC (даты окон в UTC, сверки
    /// «сегодня» без сдвига зоны).
    private static let utcGregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
}
