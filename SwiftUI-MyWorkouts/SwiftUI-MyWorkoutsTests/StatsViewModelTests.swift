import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

// MARK: - Общие фикстуры suites вкладок обзора (tasks.md 6.1)

/// In-memory БД + репозиторий со стандартным набором (паритет
/// `MainViewModelTests.makeRepository`) — тест не затирает данные
/// приложения на симуляторе.
func makeOverviewRepository() -> RoomWorkoutDataRepository {
    let standardList = StandardExercisesKt.standardExercises()
    let database = WorkoutDatabaseFactory.shared.createInMemory(
        context: IosPlatformContext.shared,
        standardExercises: standardList
    )
    return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
}

/// Дата/время начала локального дня `daysAgo` назад (entryDay ядра считает
/// календарный день записи в системной зоне — фиксируем начало дня той же
/// календарной семантики).
func overviewEntryDate(daysAgo: Int32) -> Int64 {
    let calendar = Calendar.current
    let startOfDay = calendar.startOfDay(for: Date())
    let dayStart = calendar.date(byAdding: .day, value: -Int(daysAgo), to: startOfDay) ?? startOfDay
    return Int64(dayStart.timeIntervalSince1970 * 1000)
}

/// Сохраняет REPS-запись через репозиторий и дожидается completion.
func addOverviewEntry(
    _ repository: RoomWorkoutDataRepository,
    exercise: Exercise,
    daysAgo: Int32,
    sets: Int32,
    reps: Int32
) async throws {
    let date = overviewEntryDate(daysAgo: daysAgo)
    let entry = ExerciseEntry(
        id: 0,
        exerciseId: exercise.id,
        workoutId: nil,
        date: date,
        sets: sets,
        reps: KotlinInt(int: reps),
        weightKg: nil,
        durationSec: nil,
        comment: nil,
        createdAt: date,
        modifiedAt: date
    )
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        repository.addEntry(entry: entry) { _, error in
            if let error {
                continuation.resume(throwing: error)
            } else {
                continuation.resume()
            }
        }
    }
}

/// Ждёт условие на MainActor (обновления состояния приходят из
/// Task { @MainActor } коллекторов реактивных потоков VM; замыкание —
/// неэскейпящее, наследует изоляцию вызывающего теста).
@MainActor
func waitOverviewState(
    _ message: String,
    timeout: TimeInterval = 10,
    _ condition: () -> Bool
) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
        try await Task.sleep(nanoseconds: 20_000_000)
    }
    try #require(condition(), Comment(rawValue: message))
}

// MARK: - Статистика (окна периода, агрегаты ядра — паритет add-stats-period-pager)

@MainActor
@Suite("Статистика обзора — ViewModel")
struct StatsViewModelTests {
    private func firstEntries(of repository: RoomWorkoutDataRepository) async -> [EntryWithExercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.entriesWithExercise())
        return (value as? NSArray) as? [EntryWithExercise] ?? []
    }

    // MARK: - Инициализация

    @Test("До первой эмиссии — дефолт: неделя, смещение 0, карта агрегатов пуста")
    func initialStateIsDefaultBeforeFirstEmission() {
        let viewModel = StatsViewModel(
            repository: makeOverviewRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        #expect(viewModel.uiState.period == .week, "Период по умолчанию — неделя")
        #expect(viewModel.uiState.windowOffset == 0, "Актуальное окно")
        #expect(viewModel.uiState.selected == nil, "Без drill-down")
        #expect(viewModel.uiState.statsByOffset.isEmpty, "Карта агрегатов пуста до эмиссии")
    }

    @Test("Пустой репозиторий: единственное актуальное окно, пустая страница, только «День»")
    func emptyRepositoryYieldsSingleEmptyWindow() async throws {
        let repository = makeOverviewRepository()
        let viewModel = StatsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )

        try await waitOverviewState("Карта агрегатов пришла (ключ 0)") {
            !viewModel.uiState.statsByOffset.isEmpty
        }

        #expect(viewModel.uiState.statsByOffset.keys.sorted() == [0], "Единственный ключ 0")
        let window = try #require(
            viewModel.uiState.statsByOffset[0],
            "Ключ 0 присутствует даже без записей"
        )
        #expect(window.drillGroups.isEmpty, "Пустое окно — пустая страница")
        #expect(window.categoryTotals.isEmpty, "Пустое окно — без долей категорий")
        #expect(viewModel.uiState.visiblePeriods == [.day], "Без данных виден только «День»")
    }

    // MARK: - Обратный пейджинг (add-stats-period-pager)

    @Test("Обратный пейджинг: ключи 0..maxOffset без дыр, агрегаты совпадают с ядром")
    func windowsMapCoversHistoryWithoutHolesAndMatchesKernel() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 2, reps: 10)
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 10, sets: 3, reps: 8)

        let viewModel = StatsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Агрегаты актуального окна построены") {
            !(viewModel.uiState.statsByOffset[0]?.categoryTotals.isEmpty ?? true)
        }

        // Записи «сегодня» и «10 дней назад» — две недели: ключи 0 и 1 без дыр.
        #expect(viewModel.uiState.statsByOffset.keys.sorted() == [0, 1], "Ключи 0..maxOffset без дыр")

        let kernel = await ComputeCategoryStatsKt.computeCategoryStats(
            entries: firstEntries(of: repository),
            period: .week,
            today: KotlinDates.todayLocalDate()
        )
        let currentWindow = try #require(viewModel.uiState.statsByOffset[0], "Актуальное окно в карте")
        #expect(currentWindow.categoryTotals == kernel.categoryTotals, "Доли окна — из ядра")
        #expect(currentWindow.drillGroups == kernel.drillGroups, "Записи окна — из ядра")

        // Актуальное окно недели заканчивается сегодня.
        #expect(viewModel.uiState.window.end.toEpochDays() == KotlinDates.todayLocalDate().toEpochDays())
        #expect(
            viewModel.uiState.window.start.toEpochDays() == KotlinDates.todayLocalDate().toEpochDays() - 6,
            "Окно недели: сегодня − 6 … сегодня"
        )
    }

    @Test("Пустое окно в середине истории: ключ есть, результат пуст")
    func emptyWindowInsideHistoryKeepsMapKeyWithEmptyResult() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 1, reps: 5)
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 65, sets: 1, reps: 5)

        let viewModel = StatsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Агрегаты построены") {
            !(viewModel.uiState.statsByOffset[0]?.categoryTotals.isEmpty ?? true)
        }

        viewModel.selectStatsPeriod(.month)
        try await waitOverviewState("Окна месяца пересчитаны") {
            viewModel.uiState.statsByOffset.keys.sorted() == [0, 1, 2]
        }

        let emptyWindow = try #require(viewModel.uiState.statsByOffset[1], "Ключ пустого окна есть")
        #expect(emptyWindow.drillGroups.isEmpty, "Окно 31–60 дней назад — без записей")
        #expect(emptyWindow.categoryTotals.isEmpty, "Пустое окно — пустой результат")
    }

    @Test("Смещение прижимается к глубине истории, сырой выбор в состояние не пишется")
    func windowOffsetClampsToHistoryDepth() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 1, reps: 5)
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 10, sets: 1, reps: 5)

        let viewModel = StatsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Агрегаты построены") {
            viewModel.uiState.statsByOffset.keys.sorted() == [0, 1]
        }

        viewModel.selectStatsWindow(offset: 9)

        #expect(viewModel.uiState.windowOffset == 1, "Прижим: min(9, maxOffset = 1)")
        #expect(
            viewModel.uiState.window.start.toEpochDays() == KotlinDates.todayLocalDate().toEpochDays() - 13,
            "Предыдущая неделя: сегодня − 13 … сегодня − 7"
        )
    }

    @Test("Смена периода сбрасывает смещение окна и drill-down")
    func periodChangeResetsOffsetAndDrillDown() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 1, reps: 5)
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 10, sets: 1, reps: 5)

        let viewModel = StatsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Агрегаты построены") {
            viewModel.uiState.statsByOffset.keys.sorted() == [0, 1]
        }
        viewModel.selectStatsWindow(offset: 1)
        viewModel.selectStatsCategory("PUSH")
        #expect(viewModel.uiState.selected == "PUSH", "Drill-down открыт")

        viewModel.selectStatsPeriod(.month)

        try await waitOverviewState("Период сменён") {
            viewModel.uiState.period == .month
        }
        #expect(viewModel.uiState.windowOffset == 0, "Смещение сброшено в актуальное окно")
        #expect(viewModel.uiState.selected == nil, "Drill-down сброшен")
    }

    @Test("Видимые периоды пикера — по дате самой ранней тренировки")
    func visiblePeriodsFollowEarliestEntry() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 10, sets: 1, reps: 5)

        let viewModel = StatsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Периоды видимости построены") {
            viewModel.uiState.visiblePeriods == [.day, .week, .month]
        }
    }

    // MARK: - Drill-down

    @Test("Drill-down: выбор категории и выход, аналитика категории и back")
    func categoryDrillDownSelectsAndLogs() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 1, reps: 5)

        let analytics = RecordingAnalyticsProvider()
        let viewModel = StatsViewModel(repository: repository, analyticsProvider: analytics)
        try await waitOverviewState("Агрегаты построены") {
            !(viewModel.uiState.statsByOffset[0]?.categoryTotals.isEmpty ?? true)
        }

        viewModel.selectStatsCategory("PUSH")
        #expect(viewModel.uiState.selected == "PUSH", "Имя выбранной категории в состоянии")

        viewModel.selectStatsCategory(nil)
        try await waitOverviewState("Выход из drill-down") {
            viewModel.uiState.selected == nil
        }

        let values = analytics.events.compactMap { event -> String? in
            if case let .UserAction(logged, value) = event, logged == .SELECT_STATS_CATEGORY {
                return value
            }
            return nil
        }
        #expect(values == ["push", "back"], "Аналитика: имя категории, затем back")
    }

    /// Снимок каталога (первая эмиссия exercises-флоу) — после него БД
    /// открыта и prepopulate отработал.
    private func firstCatalog(for repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }
}
