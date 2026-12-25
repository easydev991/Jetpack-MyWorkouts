import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты сида состояния UI-тестов (`UiTestSeeder`) на in-memory
/// репозитории ядра: фикстуры и архивация каталога по launch-аргументам,
/// защита от архивации всего каталога, гейт `-uiTest`. Реальный Room на
/// симуляторе; состояние читается реактивными списками (бокс kotlin.Result
/// непрозрачен — DatabaseInteropSmokeTests).
@MainActor
struct UiTestSeederTests {
    // MARK: - Кейс параметризации архивации

    /// Флаг архивации упражнений/категорий (навык swift-testing:
    /// параметризация структурой-кейсом, не private).
    struct ArchiveCase {
        let flag: String

        static let cases = [
            ArchiveCase(flag: "-uiTestArchiveAllExercisesExcept"),
            ArchiveCase(flag: "-uiTestArchiveAllCategoriesExcept")
        ]
    }

    // MARK: - Фикстуры

    /// Первый снимок потока как массив объектов ядра.
    private func items<T>(of flow: any Flow) async -> [T] {
        let value = await FlowCollectors.firstFlowValue(of: flow)
        return (value as? NSArray) as? [T] ?? []
    }

    /// Активные и архивные имена каталога для флага архивации.
    private func catalog(
        for flag: String,
        of repository: RoomWorkoutDataRepository
    ) async -> (active: [String], archived: [String]) {
        if flag == "-uiTestArchiveAllExercisesExcept" {
            let active: [Exercise] = await items(of: repository.exercises(query: ""))
            let archived: [Exercise] = await items(of: repository.archivedExercises())
            return (active.map(\.name), archived.map(\.name))
        }
        let active: [SharedKit.Category] = await items(of: repository.categories())
        let archived: [SharedKit.Category] = await items(of: repository.archivedCategories())
        return (active.map(\.name), archived.map(\.name))
    }

    /// Снимок состояния: имена активных упражнений и категорий, число записей.
    private func snapshot(
        of repository: RoomWorkoutDataRepository
    ) async -> (exercises: [String], categories: [String], entries: Int) {
        let exercises: [Exercise] = await items(of: repository.exercises(query: ""))
        let categories: [SharedKit.Category] = await items(of: repository.categories())
        let entries: [EntryListItem] = await items(of: repository.entries())
        return (exercises.map(\.name), categories.map(\.name), entries.count)
    }

    // MARK: - Архивация каталога

    @Test("Архивирует все кроме заданного: одно активное с заданным именем, остальные в архиве", arguments: ArchiveCase.cases)
    func archivesAllExceptKept(archiveCase: ArchiveCase) async throws {
        let repository = TestRepositories.makeRepository()
        let before = await catalog(for: archiveCase.flag, of: repository)
        let kept = try #require(before.active.first, "Каталог пуст — нечего оставлять активным")
        try #require(before.active.count > 1, "В каталоге должно быть что архивировать")

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", archiveCase.flag, kept],
            repository: repository
        )

        let after = await catalog(for: archiveCase.flag, of: repository)
        #expect(messages.isEmpty, "Сид не должен сообщать о сбоях")
        #expect(after.active == [kept], "Ровно одно активное — с заданным именем")
        #expect(after.archived.count == before.active.count - 1, "Все остальные — в архиве")
    }

    @Test("Имя «оставить» не найдено — ничего не архивируется, сбой в логе", arguments: ArchiveCase.cases)
    func keepsCatalogWhenKeptNameNotFound(archiveCase: ArchiveCase) async {
        let repository = TestRepositories.makeRepository()
        let before = await catalog(for: archiveCase.flag, of: repository)
        let missing = "нет-такого-имени"

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", archiveCase.flag, missing],
            repository: repository
        )

        let after = await catalog(for: archiveCase.flag, of: repository)
        #expect(after == before, "Каталог не изменился")
        #expect(messages.contains { $0.contains(missing) }, "Пропуск архивации записан в лог с именем")
    }

    // MARK: - Фикстуры

    @Test("Создать кастомное упражнение: появляется в каталоге в стандартной категории")
    func createsCustomExerciseInStandardCategory() async throws {
        let repository = TestRepositories.makeRepository()
        let categories: [SharedKit.Category] = await items(of: repository.categories())
        let name = "uitest-ex-seed"

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", "-uiTestCreateCustomExercise", name],
            repository: repository
        )

        let active: [Exercise] = await items(of: repository.exercises(query: ""))
        let created = try #require(active.first { $0.name == name }, "Упражнение не появилось в каталоге")
        #expect(messages.isEmpty, "Сид не должен сообщать о сбоях")
        #expect(created.isCustom, "Упражнение кастомное")
        #expect(categories.map(\.name).contains(created.category), "Категория упражнения — стандартная")
    }

    @Test("Создать кастомное упражнение в названной категории: категория упражнения — названная")
    func createsCustomExerciseInNamedCategory() async throws {
        let repository = TestRepositories.makeRepository()
        let category = "uitest-cat-named"
        let name = "uitest-ex-named"

        let messages = await UiTestSeeder.seed(
            arguments: [
                "-uiTest", "-uiTestCreateCustomCategory", category,
                "-uiTestCreateCustomExercise", name, "-uiTestCustomExerciseCategory", category
            ],
            repository: repository
        )

        let active: [Exercise] = await items(of: repository.exercises(query: ""))
        let created = try #require(active.first { $0.name == name }, "Упражнение не появилось в каталоге")
        #expect(messages.isEmpty, "Сид не должен сообщать о сбоях")
        #expect(created.category == category, "Категория упражнения — названная аргументом")
    }

    @Test("Названная категория упражнения не найдена — упражнение не создаётся, сбой в логе")
    func keepsCatalogWhenNamedExerciseCategoryNotFound() async {
        let repository = TestRepositories.makeRepository()
        let before: [Exercise] = await items(of: repository.exercises(query: ""))
        let name = "uitest-ex-nowhere"
        let missing = "нет-такой-категории"

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", "-uiTestCreateCustomExercise", name, "-uiTestCustomExerciseCategory", missing],
            repository: repository
        )

        let after: [Exercise] = await items(of: repository.exercises(query: ""))
        #expect(after.map(\.name) == before.map(\.name), "Упражнение не создано ни в какой категории")
        #expect(messages.contains { $0.contains(missing) }, "Сбой записан в лог с именем категории")
    }

    @Test("Создать кастомную категорию: появляется среди активных")
    func createsCustomCategory() async throws {
        let repository = TestRepositories.makeRepository()
        let name = "uitest-cat-seed"

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", "-uiTestCreateCustomCategory", name],
            repository: repository
        )

        let active: [SharedKit.Category] = await items(of: repository.categories())
        let created = try #require(active.first { $0.name == name }, "Категория не появилась среди активных")
        #expect(messages.isEmpty, "Сид не должен сообщать о сбоях")
        #expect(created.isCustom, "Категория кастомная")
    }

    @Test("Создать запись: 1 подход, 10 повторов у заданного упражнения")
    func createsEntryWithHelperValues() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog: [Exercise] = await items(of: repository.exercises(query: ""))
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В каталоге нет упражнения на повторы"
        )

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", "-uiTestCreateEntry", exercise.name],
            repository: repository
        )

        let entries: [EntryListItem] = await items(of: repository.entries())
        #expect(messages.isEmpty, "Сид не должен сообщать о сбоях")
        #expect(entries.map(\.exerciseName) == [exercise.name], "Появилась ровно одна запись — у заданного упражнения")
        let entry = try #require(entries.first)
        #expect(entry.sets == 1, "Подходов — 1, как у записи, созданной через форму")
        #expect(entry.reps?.intValue == 10, "Повторов — 10, как у записи, созданной через форму")
    }

    /// Дата записи — как у сохранённой через форму (`LocalDate` + час:минута,
    /// entryDateMillis `EntryCreateViewModel`): форма редактирования
    /// пересобирает дату из даты и времени с точностью до минуты, и запись
    /// с секундами/миллисекундами открыла бы её «грязной» — с диалогом
    /// подтверждения вместо системной кнопки «Назад».
    @Test("Создать запись: дата с точностью до минуты — форма редактирования не видит отличий")
    func createsEntryWithMinutePrecisionDate() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog: [Exercise] = await items(of: repository.exercises(query: ""))
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В каталоге нет упражнения на повторы"
        )

        let messages = await UiTestSeeder.seed(
            arguments: ["-uiTest", "-uiTestCreateEntry", exercise.name],
            repository: repository
        )

        let entries: [EntryListItem] = await items(of: repository.entries())
        #expect(messages.isEmpty, "Сид не должен сообщать о сбоях")
        let entry = try #require(entries.first)
        let stored = Date(timeIntervalSince1970: Double(entry.date) / 1000)
        let calendar = Calendar.current
        let rebuilt = calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: stored))
        #expect(
            rebuilt.map { Int64($0.timeIntervalSince1970 * 1000) } == entry.date,
            "Дата записи пересобрана из даты и час:минута не равна исходной — форма увидит несохранённые изменения"
        )
    }

    // MARK: - Гейт

    @Test("Без аргументов сида или без -uiTest состояние не меняется", arguments: [
        [],
        [
            "-uiTestCreateCustomCategory", "uitest-cat-seed",
            "-uiTestCreateCustomExercise", "uitest-ex-seed",
            "-uiTestCreateEntry", "Отжимания",
            "-uiTestArchiveAllExercisesExcept", "нет-такого-имени"
        ]
    ])
    func leavesStateUntouched(arguments: [String]) async {
        let repository = TestRepositories.makeRepository()
        let before = await snapshot(of: repository)

        UiTestSeeder.seedIfNeeded(arguments: arguments, repository: repository)

        let after = await snapshot(of: repository)
        #expect(after == before, "Состояние не изменилось")
    }

    /// Синхронный вход `App.init` блокирует main семафором: сид обязан
    /// завершиться на фоне — иначе сработает таймаут, сид не применится.
    @Test("seedIfNeeded применяет сид до возврата, не дожидаясь заблокированного main")
    func seedIfNeededAppliesSeedBeforeReturning() async {
        let repository = TestRepositories.makeRepository()

        UiTestSeeder.seedIfNeeded(
            arguments: ["-uiTest", "-uiTestCreateCustomCategory", "uitest-cat-seed"],
            repository: repository
        )

        let active: [SharedKit.Category] = await items(of: repository.categories())
        #expect(active.map(\.name).contains("uitest-cat-seed"), "Сид применён до возврата из seedIfNeeded")
    }
}
