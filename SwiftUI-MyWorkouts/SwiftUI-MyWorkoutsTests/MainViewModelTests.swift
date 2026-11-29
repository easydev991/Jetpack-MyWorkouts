import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `MainViewModel` на in-memory репозитории ядра (tasks.md 4.1,
/// паритет `MainViewModelTest.kt`): Loading до первой эмиссии, Success со
/// списком записей/пустым состоянием, requestDelete/confirmDelete/cancelDelete
/// через `pendingDeleteId`. Review-сценарии на iOS не дублируются —
/// авто-запрос оценки живёт в `AppDependencies` (секция 3.3), VM им не владеет.
@MainActor
struct MainViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    /// In-memory БД + репозиторий со стандартным набором (паритет
    /// DatabaseInteropSmokeTests.makeDatabase) — тест не затирает данные
    /// приложения на симуляторе.
    private func makeRepository() -> RoomWorkoutDataRepository {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }

    /// Снимок каталога (первая эмиссия exercises-флоу) — после него БД
    /// открыта и prepopulate отработал.
    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    private func firstEntries(of repository: RoomWorkoutDataRepository) async -> [EntryListItem] {
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem] ?? []
    }

    /// Сохраняет валидную REPS-запись через репозиторий и дожидается completion.
    private func addEntry(
        _ repository: RoomWorkoutDataRepository,
        exercise: Exercise,
        date: Int64,
        sets: Int32,
        reps: Int32
    ) async throws {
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
    /// Task { @MainActor } коллектора реактивного списка).
    private func waitUntil(
        _ condition: () -> Bool,
        _ message: Comment,
        timeout: TimeInterval = MainViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), message)
    }

    // MARK: - UiState (tasks.md 4.1)

    /// До первой эмиссии репозитория состояние — Loading (паритет
    /// state_initial_before_subscription_then_loading).
    @Test("До первой эмиссии состояние — Loading")
    func initialStateIsLoadingBeforeFirstEmission() {
        let repository = makeRepository()
        let viewModel = MainViewModel(repository: repository)

        guard case .loading = viewModel.uiState else {
            Issue.record("До первой эмиссии состояние — Loading, получено: \(viewModel.uiState)")
            return
        }
    }

    /// После эмиссии — Success со списком записей (сортировка по дате
    /// убыванию — на стороне SQL) и nil-овым pendingDeleteId (паритет
    /// state_when_subscribed_then_success_with_entries).
    @Test("После эмиссии состояние — Success с записями, отсортированными по дате убыванию")
    func successAfterEmissionContainsSeededEntriesSortedByDateDesc() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        try await addEntry(repository, exercise: exercise, date: 1_721_000_000_000, sets: 4, reps: 10)
        try await addEntry(repository, exercise: exercise, date: 1_721_100_000_000, sets: 3, reps: 8)

        let viewModel = MainViewModel(repository: repository)
        try await waitUntil(
            {
                if case let .success(entries, _) = viewModel.uiState {
                    return entries.count == 2
                }
                return false
            },
            "После эмиссии состояние — Success с двумя записями"
        )

        guard case let .success(entries, pending) = viewModel.uiState else {
            Issue.record("Ожидался Success, получено: \(viewModel.uiState)")
            return
        }
        #expect(entries.count == 2, "Записи приходят из реактивного источника")
        #expect(
            entries.first?.date == Int64(1_721_100_000_000),
            "Сортировка по дате убыванию (SQL)"
        )
        #expect(pending == nil, "Без действий пользователя pendingDeleteId = nil")
    }

    /// Пустой репозиторий — тоже Success, entries пуст (паритет
    /// success_when_entries_empty_then_entries_is_empty).
    @Test("Пустой репозиторий даёт Success с пустым списком записей")
    func emptyRepositoryYieldsSuccessWithEmptyEntries() async throws {
        let repository = makeRepository()
        _ = await firstCatalog(of: repository)

        let viewModel = MainViewModel(repository: repository)
        try await waitUntil(
            {
                if case let .success(entries, _) = viewModel.uiState {
                    return entries.isEmpty
                }
                return false
            },
            "Даже пустой список — Success с пустым entries"
        )
    }

    // MARK: - Удаление через pendingDeleteId

    /// requestDelete выставляет pendingDeleteId = id записи, список не трогается
    /// (паритет request_delete_then_pending_delete_id_set).
    @Test("requestDelete выставляет pendingDeleteId и не трогает список")
    func requestDeleteSetsPendingDeleteId() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addEntry(repository, exercise: exercise, date: 1_721_000_000_000, sets: 4, reps: 10)

        let viewModel = MainViewModel(repository: repository)
        try await waitUntil(
            {
                if case let .success(entries, _) = viewModel.uiState {
                    return entries.count == 1
                }
                return false
            },
            "Список загружен"
        )
        guard case let .success(entries, _) = viewModel.uiState else {
            Issue.record("Ожидался Success")
            return
        }
        let item = try #require(entries.first)

        viewModel.requestDelete(item: item)

        guard case let .success(updated, pending) = viewModel.uiState else {
            Issue.record("requestDelete не меняет sealed-тип состояния")
            return
        }
        #expect(pending == item.id, "pendingDeleteId = id переданной записи")
        #expect(updated.count == 1, "requestDelete не удаляет запись")
    }

    /// cancelDelete очищает pending без вызова deleteEntry — список не меняется
    /// (паритет cancel_delete_clears_pending_without_calling_delete).
    @Test("cancelDelete очищает pending без вызова deleteEntry")
    func cancelDeleteClearsPendingWithoutDeleting() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addEntry(repository, exercise: exercise, date: 1_721_000_000_000, sets: 4, reps: 10)

        let viewModel = MainViewModel(repository: repository)
        try await waitUntil(
            {
                if case let .success(entries, _) = viewModel.uiState {
                    return entries.count == 1
                }
                return false
            },
            "Список загружен"
        )
        guard case let .success(entries, _) = viewModel.uiState else {
            Issue.record("Ожидался Success")
            return
        }
        let item = try #require(entries.first)
        viewModel.requestDelete(item: item)
        viewModel.cancelDelete()

        guard case let .success(updated, pending) = viewModel.uiState else {
            Issue.record("cancelDelete не меняет sealed-тип состояния")
            return
        }
        #expect(pending == nil, "pendingDeleteId очищен после cancelDelete")
        #expect(updated.count == 1, "cancelDelete не вызывает deleteEntry — список не изменился")
    }

    /// confirmDelete удаляет запись (список реактивно обновляется) и очищает
    /// pending (паритет confirm_delete_calls_delete_entry_and_clears_pending).
    @Test("confirmDelete удаляет запись и очищает pending")
    func confirmDeleteRemovesEntryAndClearsPending() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addEntry(repository, exercise: exercise, date: 1_721_000_000_000, sets: 4, reps: 10)
        try await addEntry(repository, exercise: exercise, date: 1_721_100_000_000, sets: 3, reps: 8)

        let viewModel = MainViewModel(repository: repository)
        try await waitUntil(
            {
                if case let .success(entries, _) = viewModel.uiState {
                    return entries.count == 2
                }
                return false
            },
            "Список загружен"
        )
        guard case let .success(entries, _) = viewModel.uiState else {
            Issue.record("Ожидался Success")
            return
        }
        let deleted = try #require(entries.first, "Первая запись — самая свежая")

        viewModel.requestDelete(item: deleted)
        viewModel.confirmDelete()

        try await waitUntil(
            {
                if case let .success(updated, pending) = viewModel.uiState {
                    return updated.count == 1 && pending == nil
                }
                return false
            },
            "После успешного удаления pending очищен, запись исчезла из списка"
        )
        guard case let .success(updated, _) = viewModel.uiState else {
            Issue.record("После удаления — Success")
            return
        }
        #expect(
            updated.first?.date == Int64(1_721_000_000_000),
            "Осталась только более ранняя запись"
        )
    }
}
