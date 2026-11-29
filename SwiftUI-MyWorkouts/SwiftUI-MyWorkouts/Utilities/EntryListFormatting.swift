import Foundation
import SharedKit

/// Форматирование списка записей (namespace со static-функциями, паритет
/// DurationFormatter): группировка по дням и подписи заголовков секций.
/// Чистые функции — unit-тесты (EntryListFormattingTests).
enum EntryListFormatting {
    /// Группирует записи по календарному дню в зоне `calendar`
    /// (паритет `groupEntriesByDate`, EntryDateGrouper.kt:29): вход
    /// сортируется по дате убыванием до группировки — секции и записи
    /// строго по убыванию независимо от порядка входа; пустых секций
    /// не бывает.
    static func groupEntriesByDate(
        _ entries: [EntryListItem],
        calendar: Calendar = .current
    ) -> [DateSection] {
        let sorted = entries.sorted { $0.date > $1.date }
        var sections: [DateSection] = []
        for item in sorted {
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(item.date) / 1000))
            if var last = sections.popLast() {
                if calendar.isDate(last.date, inSameDayAs: day) {
                    last.items.append(item)
                    sections.append(last)
                    continue
                }
                // День сменился — секция возвращается в список перед новой
                // (паритет Kotlin groupBy: секции не теряются)
                sections.append(last)
            }
            sections.append(DateSection(date: day, items: [item]))
        }
        return sections
    }

    /// Правило выбора формата даты-заголовка секции (паритет
    /// `sectionDateLabel`, SectionDateFormatter.kt:28): сегодня — без
    /// заголовка (`nil`), «Вчера», короткий `EEE, d MMM` — для дат текущего
    /// года, `EEE, dd.MM.yyyy` — для прошлых лет. Форматтеры и подпись
    /// «Вчера» — параметры: чистая функция тестируется на фиксированной
    /// локали/зоне.
    static func sectionDateLabel(
        date: Date,
        today: Date,
        calendar: Calendar = .current,
        yesterdayLabel: String,
        currentYearFormatter: DateFormatter,
        archiveFormatter: DateFormatter
    ) -> String? {
        if calendar.isDate(date, inSameDayAs: today) {
            return nil
        }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        if calendar.isDate(date, inSameDayAs: yesterday) {
            return yesterdayLabel
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: today) {
            return currentYearFormatter.string(from: date)
        }
        return archiveFormatter.string(from: date)
    }
}
