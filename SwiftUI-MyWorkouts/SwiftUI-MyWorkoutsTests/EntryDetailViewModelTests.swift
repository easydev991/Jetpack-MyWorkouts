import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

// Фейк порта сбоев — общий internal-двойник тест-таргета
// (`NoopCrashReporter` из ExercisesViewModelTests.swift): VM-факапы в этих
// сценариях не ожидаются.

/// Unit-тесты `EntryDetailViewModel` на in-memory репозитории ядра
/// (паритет EntryDetailViewModelTest.kt): Loading до первой эмиссии,
/// Success с деталями записи, error для несуществующего id, трёхшаговое
/// удаление requestDelete/confirmDelete(onDeleted)/cancelDelete.
@MainActor
struct EntryDetailViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры (паритет MainViewModelTests)

    /// In-memory БД + репозиторий со стандартным набором — тест не затирает
    /// данные приложения на симуляторе.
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

    /// Снимок списка записей.
    private func firstEntries(of repository: RoomWorkoutDataRepository) async -> [EntryListItem] {
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem] ?? []
    }

    /// Сохраняет валидную REPS-запись через репозиторий и возвращает её id
    /// из реактивного списка.
    private func addEntry(
        _ repository: RoomWorkoutDataRepository,
        exercise: Exercise
    ) async throws -> Int64 {
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: exercise.id,
            workoutId: nil,
            date: 1_721_000_000_000,
            sets: 4,
            reps: KotlinInt(int: 10),
            weightKg: nil,
            durationSec: nil,
            comment: nil,
            createdAt: 1_721_000_000_000,
            modifiedAt: 1_721_000_000_000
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
        return try #require(await (firstEntries(of: repository)).first?.id, "Запись появилась в списке")
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: Testing.Comment,
        timeout: TimeInterval = EntryDetailViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), message)
    }

    private func makeViewModel(repository: RoomWorkoutDataRepository, entryId: Int64) -> EntryDetailViewModel {
        EntryDetailViewModel(
            repository: repository,
            entryId: entryId,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
    }

    // MARK: - Состояния

    /// До первой эмиссии репозитория состояние — Loading.
    @Test("До первой эмиссии состояние — Loading")
    func initialStateIsLoading() {
        let viewModel = makeViewModel(repository: makeRepository(), entryId: 1)

        guard case .loading = viewModel.uiState else {
            Issue.record("Ожидался Loading, получено: \(viewModel.uiState)")
            return
        }
    }

    /// После эмиссии — Success с деталями записи (id совпадает).
    @Test("После эмиссии состояние — Success с деталями записи")
    func successAfterEmissionContainsEntry() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let entryId = try await addEntry(repository, exercise: exercise)

        let viewModel = makeViewModel(repository: repository, entryId: entryId)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == entryId
                }
                return false
            },
            "Состояние Success с деталями вставленной записи"
        )
    }

    /// Несуществующий id (nil от entryById) — состояние error («не найдена»).
    @Test("Несуществующий id — состояние error")
    func missingEntryIsError() async throws {
        let repository = makeRepository()
        _ = await firstCatalog(of: repository) // БД открыта, prepopulate отработал

        let viewModel = makeViewModel(repository: repository, entryId: 999)
        try await waitUntil(
            {
                if case .error = viewModel.uiState {
                    return true
                }
                return false
            },
            "Отсутствующая запись — состояние error"
        )
    }

    // MARK: - Удаление (design Decision 4)

    /// requestDelete открывает алерт, cancelDelete закрывает без удаления.
    @Test("cancelDelete закрывает алерт и не удаляет запись")
    func cancelDeleteKeepsEntry() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let entryId = try await addEntry(repository, exercise: exercise)
        let viewModel = makeViewModel(repository: repository, entryId: entryId)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == entryId
                }
                return false
            },
            "Запись загружена"
        )

        viewModel.requestDelete()
        #expect(viewModel.pendingDelete, "Алерт подтверждения открыт")

        viewModel.cancelDelete()
        #expect(!viewModel.pendingDelete, "Алерт закрыт без удаления")
        let entries = await firstEntries(of: repository)
        #expect(entries.contains { $0.id == entryId }, "Запись осталась в списке")
    }

    /// confirmDelete удаляет запись: вызывается onDeleted (навигация назад),
    /// алерт закрыт, реактивное состояние уходит в error (nil-эмиссия).
    @Test("confirmDelete удаляет запись и зовёт onDeleted")
    func confirmDeletePopsAndEmitsNil() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let entryId = try await addEntry(repository, exercise: exercise)
        let viewModel = makeViewModel(repository: repository, entryId: entryId)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == entryId
                }
                return false
            },
            "Запись загружена"
        )

        var onDeletedCalled = false
        viewModel.requestDelete()
        viewModel.confirmDelete { onDeletedCalled = true }

        try await waitUntil(
            { onDeletedCalled },
            "onDeleted вызван после подтверждения удаления"
        )
        #expect(!viewModel.pendingDelete, "Алерт закрыт")
        // nil-эмиссия приходит в реактивный коллектор отдельным событием —
        // может запаздывать за onDeleted (гонка под нагрузкой полного
        // прогона), ждём переход, а не проверяем мгновенно.
        try await waitUntil(
            {
                if case .error = viewModel.uiState {
                    return true
                }
                return false
            },
            "После удаления реактивное состояние — error (nil-эмиссия), получено: \(viewModel.uiState)"
        )
        let entries = await firstEntries(of: repository)
        #expect(!entries.contains { $0.id == entryId }, "Запись удалена из списка")
    }
}
