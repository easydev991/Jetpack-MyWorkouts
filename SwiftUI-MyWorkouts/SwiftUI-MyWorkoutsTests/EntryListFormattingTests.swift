import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Тесты чистой логики главного экрана и экранов entry-флоу (tasks.md 4.2,
/// паритет JVM-тестов Android): группировка записей по дням
/// (`EntryDateGrouper.kt`), правило заголовков секций
/// (`SectionDateFormatter.sectionLabel`), форматтеры значения/веса/
/// длительности/даты деталей (`EntryValueFormatter.kt`, `DurationFormatter.kt`).
@MainActor
struct EntryListFormattingTests {
    // MARK: - Фикстуры

    /// Детерминированный календарь UTC — даты фикстур не зависят от зоны машины.
    private let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Foundation.TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// Epoch millis из компонентов UTC-даты.
    private func millis(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 12,
        minute: Int = 0
    ) -> Int64 {
        let date = utcCalendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        )!
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    /// Запись-фикстура с минимальным набором полей.
    private func entry(
        id: Int64,
        date: Int64,
        sets: Int32 = 3,
        reps: Int32? = 10,
        durationSec: Int32? = nil,
        weightKg: Double? = nil
    ) -> EntryListItem {
        EntryListItem(
            id: id,
            exerciseName: "Pull-ups",
            iconNumber: nil,
            sets: sets,
            reps: reps.map { KotlinInt(int: $0) },
            durationSec: durationSec.map { KotlinInt(int: $0) },
            weightKg: weightKg.map { KotlinDouble(double: $0) },
            comment: nil,
            date: date
        )
    }

    /// Форматтеры с фиксированной POSIX-локалью — строки детерминированы
    /// (паритет JVM-тестов Android: DateTimeFormatter с явной локалью).
    private let currentYearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Foundation.TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE, d MMM"
        return formatter
    }()

    private let archiveFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Foundation.TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE, dd.MM.yyyy"
        return formatter
    }()

    // MARK: - Группировка по дням (паритет EntryDateGrouper.kt)

    /// Вход сортируется по дате убыванием до группировки: секции и записи
    /// строго по убыванию независимо от порядка входа (design Decision 1).
    @Test("Группировка сортирует секции и записи внутри секций по дате убыванием")
    func groupEntriesSortsSectionsAndItemsDescending() {
        let sections = EntryListFormatting.groupEntriesByDate(
            [
                entry(id: 1, date: millis(2026, 11, 15, hour: 9)),
                entry(id: 2, date: millis(2026, 11, 17, hour: 8)),
                entry(id: 3, date: millis(2026, 11, 17, hour: 20)),
                entry(id: 4, date: millis(2026, 11, 16, hour: 22))
            ],
            calendar: utcCalendar
        )

        #expect(sections.count == 3, "Три дня входа — три секции")
        #expect(
            sections.map { section in section.items.map(\.id) } == [[3, 2], [4], [1]],
            "Секции и записи внутри секций — по убыванию даты"
        )
    }

    /// Записи одного календарного дня (в зоне календаря) попадают в одну
    /// секцию, пустых секций не бывает.
    @Test("Записи одного календарного дня попадают в одну секцию")
    func groupEntriesSameDayIntoSingleSection() throws {
        let sections = EntryListFormatting.groupEntriesByDate(
            [
                entry(id: 1, date: millis(2026, 11, 17, hour: 7, minute: 5)),
                entry(id: 2, date: millis(2026, 11, 17, hour: 23, minute: 40))
            ],
            calendar: utcCalendar
        )

        #expect(sections.count == 1, "Обе записи одного дня — одна секция")
        let section = try #require(sections.first, "Секция должна существовать")
        #expect(section.items.map(\.id) == [2, 1])
    }

    /// Граница дня зависит от зоны календаря: моменты 23:30 и 00:10 UTC —
    /// разные дни в UTC, но один день в зоне UTC+2.
    @Test("Граница дня зависит от зоны календаря (UTC и UTC+2 дают разную группировку)")
    func groupEntriesRespectsCalendarZone() throws {
        var shifted = Calendar(identifier: .gregorian)
        let shiftedZone = Foundation.TimeZone(identifier: "UTC+02:00")
        shifted.timeZone = try #require(shiftedZone, "Зона UTC+02:00 недоступна")

        let utcInput = [
            entry(id: 1, date: millis(2026, 11, 17, hour: 23, minute: 30)),
            entry(id: 2, date: millis(2026, 11, 18, hour: 0, minute: 10))
        ]

        #expect(EntryListFormatting.groupEntriesByDate(utcInput, calendar: utcCalendar).count == 2, "В UTC — разные дни")
        #expect(EntryListFormatting.groupEntriesByDate(utcInput, calendar: shifted).count == 1, "В UTC+2 — один день")
    }

    // MARK: - Заголовки секций (паритет SectionDateFormatter.sectionLabel)

    /// Сегодня — без заголовка (`nil`).
    @Test("Секция «Сегодня» рендерится без заголовка")
    func sectionLabelTodayReturnsNil() throws {
        let today = try utcCalendar.startOfDay(
            for: #require(utcCalendar.date(from: DateComponents(year: 2026, month: 11, day: 17)))
        )
        let label = EntryListFormatting.sectionDateLabel(
            date: today,
            today: today,
            calendar: utcCalendar,
            yesterdayLabel: "Yesterday",
            currentYearFormatter: currentYearFormatter,
            archiveFormatter: archiveFormatter
        )
        #expect(label == nil, "Секция «Сегодня» рендерится без заголовка")
    }

    /// Вчера — готовая локализованная подпись.
    @Test("Секция «Вчера» получает готовую локализованную подпись")
    func sectionLabelYesterdayReturnsLabel() throws {
        let today = try #require(utcCalendar.date(from: DateComponents(year: 2026, month: 11, day: 17)))
        let yesterday = try #require(utcCalendar.date(byAdding: .day, value: -1, to: today))
        let label = EntryListFormatting.sectionDateLabel(
            date: yesterday,
            today: today,
            calendar: utcCalendar,
            yesterdayLabel: "Yesterday",
            currentYearFormatter: currentYearFormatter,
            archiveFormatter: archiveFormatter
        )
        #expect(label == "Yesterday")
    }

    /// Другой день текущего года — короткий формат `EEE, d MMM`.
    @Test("День текущего года форматируется коротким паттерном EEE, d MMM")
    func sectionLabelCurrentYearShortFormat() throws {
        let today = try #require(utcCalendar.date(from: DateComponents(year: 2026, month: 11, day: 17)))
        let earlier = try #require(utcCalendar.date(from: DateComponents(year: 2026, month: 3, day: 5)))
        let label = EntryListFormatting.sectionDateLabel(
            date: earlier,
            today: today,
            calendar: utcCalendar,
            yesterdayLabel: "Yesterday",
            currentYearFormatter: currentYearFormatter,
            archiveFormatter: archiveFormatter
        )
        #expect(label == "Thu, 5 Mar", "Ожидается формат EEE, d MMM")
    }

    /// День прошлых лет — архивный формат `EEE, dd.MM.yyyy`.
    @Test("День прошлых лет форматируется архивным паттерном EEE, dd.MM.yyyy")
    func sectionLabelPastYearArchiveFormat() throws {
        let today = try #require(utcCalendar.date(from: DateComponents(year: 2026, month: 11, day: 17)))
        let pastYear = try #require(utcCalendar.date(from: DateComponents(year: 2025, month: 9, day: 20)))
        let label = EntryListFormatting.sectionDateLabel(
            date: pastYear,
            today: today,
            calendar: utcCalendar,
            yesterdayLabel: "Yesterday",
            currentYearFormatter: currentYearFormatter,
            archiveFormatter: archiveFormatter
        )
        #expect(label == "Sat, 20.09.2025", "Ожидается формат EEE, dd.MM.yyyy")
    }

    // MARK: - Значение записи (паритет EntryValueFormatter.kt)

    struct EntryValueCase {
        let sets: Int32
        let value: String
        let expected: String
    }

    /// Один подход — только значение, несколько — «подходы × значение».
    @Test(
        "Значение записи: один подход — только значение, несколько — «подходы × значение»",
        arguments: [
            EntryValueCase(sets: 1, value: "10", expected: "10"),
            EntryValueCase(sets: 4, value: "10", expected: "4 х 10")
        ]
    )
    func formatEntryValueJoinsSetsAndValue(testCase: EntryValueCase) {
        #expect(
            EntryValueFormatter.formatEntryValue(sets: testCase.sets, value: testCase.value, separator: " х ")
                == testCase.expected
        )
    }

    struct WeightCase {
        let weightKg: Double
        let expected: String
    }

    /// Целые килограммы — без дробной части, дробные — как введены.
    @Test(
        "Вес: целые килограммы без дробной части, дробные — как введены",
        arguments: [
            WeightCase(weightKg: 5.0, expected: "5"),
            WeightCase(weightKg: 2.5, expected: "2.5")
        ]
    )
    func formatWeightTrimsTrailingZeros(testCase: WeightCase) {
        #expect(EntryValueFormatter.formatWeightKg(testCase.weightKg) == testCase.expected)
    }

    struct EntryDetailsValueCase {
        let sets: Int32
        let value: String
        let weightSuffix: String?
        let expected: String
    }

    /// Значение деталей: базовое «подходы × значение» плюс суффикс веса
    /// одной строкой через пробел; без веса — только базовое значение.
    @Test(
        "Значение деталей дополняется суффиксом веса одной строкой через пробел",
        arguments: [
            EntryDetailsValueCase(sets: 4, value: "10", weightSuffix: "(+ 5 кг)", expected: "4 х 10 (+ 5 кг)"),
            EntryDetailsValueCase(sets: 1, value: "20 сек", weightSuffix: nil, expected: "20 сек")
        ]
    )
    func formatEntryDetailsAppendsWeightSuffix(testCase: EntryDetailsValueCase) {
        #expect(
            EntryValueFormatter.formatEntryDetailsValue(
                sets: testCase.sets,
                value: testCase.value,
                separator: " х ",
                weightSuffix: testCase.weightSuffix
            ) == testCase.expected
        )
    }

    // MARK: - Длительность (паритет DurationFormatter.formatDuration)

    struct DurationCase {
        let seconds: Int32
        let hoursText: String
        let expected: String
    }

    /// Нулевые части опускаются: «5 сек», «2 мин 30 сек», «1 час».
    @Test(
        "Длительность опускает нулевые части",
        arguments: [
            DurationCase(seconds: 5, hoursText: "", expected: "5 сек"),
            DurationCase(seconds: 150, hoursText: "", expected: "2 мин 30 сек"),
            DurationCase(seconds: 3600, hoursText: "1 час", expected: "1 час"),
            DurationCase(seconds: 5400, hoursText: "1 час", expected: "1 час 30 мин")
        ]
    )
    func formatDurationOmitsZeroParts(testCase: DurationCase) {
        #expect(
            DurationFormatter.formatDuration(
                testCase.seconds,
                hoursText: testCase.hoursText,
                minutesShort: "мин",
                secondsShort: "сек"
            ) == testCase.expected
        )
    }

    // MARK: - Дата/время деталей (паритет formatDetailDateTime)

    /// Паттерн `d MMMM yyyy, HH:mm` с явной локалью.
    @Test("Дата/время деталей форматируется паттерном d MMMM yyyy, HH:mm")
    func formatDetailDateTimeUsesDetailPattern() throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Foundation.TimeZone(identifier: "UTC")
        formatter.dateFormat = "d MMMM yyyy, HH:mm"
        let expected = formatter.string(
            from: Date(timeIntervalSince1970: Double(millis(2025, 9, 20, hour: 18, minute: 30) / 1000))
        )
        let utcZone = Foundation.TimeZone(identifier: "UTC")
        let timeZone = try #require(utcZone, "Зона UTC недоступна")
        let actual = EntryValueFormatter.formatDetailDateTime(
            millis(2025, 9, 20, hour: 18, minute: 30),
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: timeZone
        )
        #expect(actual == expected, "Ожидается паттерн d MMMM yyyy, HH:mm")
    }
}
