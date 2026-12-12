import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

// Фейк порта сбоев — общий internal-двойник тест-таргета
// (`NoopCrashReporter` из ExercisesViewModelTests.swift); Recording-провайдер
// аналитики — тоже общий двойник таргета.

/// Unit-тесты `ExerciseDetailViewModel` на in-memory репозитории ядра
/// (паритет ExerciseDetailViewModelTest.kt): Loading до первой эмиссии,
/// Success с деталями упражнения, error для отсутствующего id, пре-чек
/// `exerciseIdsWithLinkedEntries` при requestDelete (снекбар без алерта),
/// трёхшаговое удаление requestDelete/confirmDelete(onDeleted)/cancelDelete,
/// маппинг failure и one-shot сброс снекбара.
@MainActor
struct ExerciseDetailViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры (паттерн EntryDetailViewModelTests / ExercisesViewModelTests)

    /// In-memory БД + репозиторий со стандартным набором — тест не затирает
    /// данные приложения на симуляторе.
    /// Снимок каталога (первая эмиссия exercises-флоу) — после него БД
    /// открыта и prepopulate отработал.
    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    /// Снимок pre-check-потока id упражнений со связанными записями.
    private func firstLinkedIds(of repository: RoomWorkoutDataRepository) async -> Set<Int64> {
        let value = await FlowCollectors.firstFlowValue(of: repository.exerciseIdsWithLinkedEntries())
        return Set((value as? NSSet ?? NSSet()).compactMap { ($0 as? NSNumber)?.int64Value })
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = ExerciseDetailViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    /// Вставляет пользовательское упражнение через репозиторий и возвращает
    /// его id из реактивного каталога (исход addExercise непрозрачен —
    /// прецедент ExercisesViewModelTests).
    @discardableResult
    private func addCustomExercise(
        _ repository: RoomWorkoutDataRepository,
        name: String,
        category: String
    ) async throws -> Int64 {
        let exercise = Exercise(
            id: 0,
            name: name,
            category: category,
            isCustom: true,
            comment: nil,
            createdAt: 1_700_000_000_000,
            measuredBy: .reps,
            isArchived: false,
            iconNumber: nil
        )
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.addExercise(exercise: exercise) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        let catalog = await firstCatalog(of: repository)
        return try #require(
            catalog.first { $0.name == name }?.id,
            "Упражнение «\(name)» не появилось в каталоге после вставки"
        )
    }

    /// Сохраняет валидную REPS-запись через репозиторий (FK-сценарий пре-чека).
    private func addEntry(_ repository: RoomWorkoutDataRepository, exercise: Exercise) async throws {
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: exercise.id,
            workoutId: nil,
            date: 1_700_000_000_000,
            sets: 5,
            reps: KotlinInt(int: 5),
            weightKg: nil,
            durationSec: nil,
            comment: nil,
            createdAt: 1_700_000_000_000,
            modifiedAt: 1_700_000_000_000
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

    private func makeViewModel(
        repository: RoomWorkoutDataRepository,
        exerciseId: Int64,
        analytics: AnalyticsProvider = NoopAnalyticsProvider()
    ) -> ExerciseDetailViewModel {
        ExerciseDetailViewModel(
            repository: repository,
            exerciseId: exerciseId,
            analyticsProvider: analytics,
            crashReporter: NoopCrashReporter()
        )
    }

    // MARK: - Состояния

    /// До первой эмиссии репозитория состояние — Loading.
    @Test("До первой эмиссии состояние — Loading")
    func initialStateIsLoading() {
        let viewModel = makeViewModel(repository: TestRepositories.makeRepository(), exerciseId: 1)

        guard case .loading = viewModel.uiState else {
            Issue.record("Ожидался Loading, получено: \(viewModel.uiState)")
            return
        }
    }

    /// После эмиссии — Success с деталями упражнения (id совпадает).
    @Test("После эмиссии состояние — Success с деталями упражнения")
    func successAfterEmissionContainsExercise() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.isCustom == false }, "Стандартное упражнение из prepopulate")

        let viewModel = makeViewModel(repository: repository, exerciseId: exercise.id)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exercise.id
                }
                return false
            },
            "Состояние Success с деталями упражнения каталога"
        )
    }

    /// Отсутствующий id (удалено/заархивировано извне) — состояние error,
    /// не вечный Loading.
    @Test("Отсутствующий id — состояние error")
    func missingExerciseIsError() async throws {
        let repository = TestRepositories.makeRepository()
        _ = await firstCatalog(of: repository) // БД открыта, prepopulate отработал

        let viewModel = makeViewModel(repository: repository, exerciseId: 999)
        try await waitUntil(
            {
                if case .error = viewModel.uiState {
                    return true
                }
                return false
            },
            "Отсутствующее упражнение — состояние error"
        )
    }

    /// Обновление упражнения в потоке каталога приходит в Success свежими
    /// данными (реактивный экран просмотра, design D4).
    @Test("Обновление в каталоге — Success с новыми данными")
    func exerciseUpdatedInFlowShowsNewData() async throws {
        let repository = TestRepositories.makeRepository()
        let exerciseId = try await addCustomExercise(repository, name: "Тест-обновление", category: "PUSH")
        let viewModel = makeViewModel(repository: repository, exerciseId: exerciseId)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exerciseId && data.name == "Тест-обновление"
                }
                return false
            },
            "Исходное состояние Success"
        )

        let catalog = await firstCatalog(of: repository)
        let updated = try #require(
            catalog.first { $0.id == exerciseId },
            "Упражнение найдено в каталоге для правки"
        )
        let edited = Exercise(
            id: updated.id,
            name: "Тест-обновление 2",
            category: updated.category,
            isCustom: true,
            comment: updated.comment,
            createdAt: updated.createdAt,
            measuredBy: updated.measuredBy,
            isArchived: updated.isArchived,
            iconNumber: updated.iconNumber
        )
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.updateExercise(exercise: edited) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }

        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exerciseId && data.name == "Тест-обновление 2"
                }
                return false
            },
            "Success с обновлённым названием без пере-подписки"
        )
    }

    // MARK: - Пре-чек удаления (design D6)

    /// requestDelete при связанных записях — one-shot снекбар
    /// HasLinkedEntries без открытия алерта.
    @Test("requestDelete с записями — снекбар HasLinkedEntries без алерта")
    func requestDeleteWithLinkedEntriesShowsSnackbarWithoutAlert() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.isCustom == false }, "Стандартное упражнение")
        try await addEntry(repository, exercise: exercise)
        let linkedIds = await firstLinkedIds(of: repository)
        try #require(linkedIds.contains(exercise.id), "Запись создана: id в pre-check-потоке")

        let viewModel = makeViewModel(repository: repository, exerciseId: exercise.id)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exercise.id
                }
                return false
            },
            "Состояние Success"
        )

        viewModel.requestDelete()
        #expect(viewModel.deleteError === DeleteExerciseError.HasLinkedEntries.shared, "Снекбар HasLinkedEntries")
        #expect(!viewModel.pendingDelete, "Алерт подтверждения не открыт")
    }

    // MARK: - Трёхшаговое удаление (design D6)

    /// requestDelete без записей открывает алерт, cancelDelete закрывает
    /// без удаления.
    @Test("cancelDelete закрывает алерт и не удаляет упражнение")
    func cancelDeleteKeepsExercise() async throws {
        let repository = TestRepositories.makeRepository()
        let exerciseId = try await addCustomExercise(repository, name: "Тест-отмена", category: "PUSH")
        let viewModel = makeViewModel(repository: repository, exerciseId: exerciseId)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exerciseId
                }
                return false
            },
            "Упражнение загружено"
        )

        viewModel.requestDelete()
        #expect(viewModel.pendingDelete, "Алерт подтверждения открыт")

        viewModel.cancelDelete()
        #expect(!viewModel.pendingDelete, "Алерт закрыт без удаления")
        let catalog = await firstCatalog(of: repository)
        #expect(catalog.contains { $0.id == exerciseId }, "Упражнение осталось в каталоге")
    }

    /// confirmDelete удаляет упражнение: вызывается onDeleted (навигация
    /// назад), алерт закрыт, логируется user_action DELETE (design D7),
    /// реактивное состояние уходит в error.
    @Test("confirmDelete удаляет упражнение, логирует DELETE и зовёт onDeleted")
    func confirmDeleteDeletesExerciseLogsActionAndCallsOnDeleted() async throws {
        let repository = TestRepositories.makeRepository()
        let analytics = RecordingAnalyticsProvider()
        let exerciseId = try await addCustomExercise(repository, name: "Тест-удаление", category: "PUSH")
        let viewModel = makeViewModel(repository: repository, exerciseId: exerciseId, analytics: analytics)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exerciseId
                }
                return false
            },
            "Упражнение загружено"
        )

        var onDeletedCalled = false
        viewModel.requestDelete()
        #expect(viewModel.pendingDelete, "Алерт подтверждения открыт")
        viewModel.confirmDelete { onDeletedCalled = true }

        try await waitUntil({ onDeletedCalled }, "onDeleted вызван после подтверждения удаления")
        #expect(!viewModel.pendingDelete, "Алерт закрыт")
        #expect(viewModel.deleteError == nil, "Снекбар не показан при успехе")
        #expect(analytics.hasUserAction(.DELETE), "user_action DELETE на действии (design D7)")
        // nil-эмиссия каталога приходит в реактивный коллектор отдельным
        // событием — ждём переход, а не проверяем мгновенно.
        try await waitUntil(
            {
                if case .error = viewModel.uiState {
                    return true
                }
                return false
            },
            "После удаления реактивное состояние — error, получено: \(viewModel.uiState)"
        )
        let catalog = await firstCatalog(of: repository)
        #expect(!catalog.contains { $0.id == exerciseId }, "Упражнение удалено из каталога")
    }

    // MARK: - Маппинг failure (design D6/D7)

    /// confirmDelete стандартного упражнения — типизированный снекбар
    /// StandardExercise, app_error, onDeleted не вызывается.
    @Test("confirmDelete стандартного упражнения — снекбар StandardExercise и app_error")
    func confirmDeleteOnStandardExerciseFailureSetsSnackbar() async throws {
        let repository = TestRepositories.makeRepository()
        let analytics = RecordingAnalyticsProvider()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.isCustom == false }, "Стандартное упражнение")
        let viewModel = makeViewModel(repository: repository, exerciseId: exercise.id, analytics: analytics)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exercise.id
                }
                return false
            },
            "Упражнение загружено"
        )

        var onDeletedCalled = false
        viewModel.requestDelete()
        #expect(viewModel.pendingDelete, "Алерт открыт: пре-чек записей не сработал")
        viewModel.confirmDelete { onDeletedCalled = true }

        try await waitUntil(
            { viewModel.deleteError === DeleteExerciseError.StandardExercise.shared },
            "Снекбар StandardExercise после failure"
        )
        #expect(!viewModel.pendingDelete, "Алерт закрыт")
        #expect(!onDeletedCalled, "onDeleted при провале не вызывается")
        #expect(analytics.hasUserAction(.DELETE), "user_action DELETE на вызове действия (design D7)")
        #expect(analytics.hasAppError(.DELETE_EXERCISE), "app_error DELETE_EXERCISE на сбое (design D7)")
    }

    /// Failure LinkedEntries при подтверждении (запись добавлена после
    /// открытия алерта) — снекбар HasLinkedEntries; onErrorShown сбрасывает
    /// one-shot канал.
    @Test("confirmDelete failure LinkedEntries — снекбар и onErrorShown сбрасывает")
    func confirmDeleteOnLinkedEntriesFailureSetsSnackbarAndOnErrorShownResets() async throws {
        let repository = TestRepositories.makeRepository()
        let exerciseId = try await addCustomExercise(repository, name: "Тест-FK", category: "PUSH")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == exerciseId }, "Упражнение из каталога")
        let viewModel = makeViewModel(repository: repository, exerciseId: exerciseId)
        try await waitUntil(
            {
                if case let .success(data) = viewModel.uiState {
                    return data.id == exerciseId
                }
                return false
            },
            "Упражнение загружено"
        )

        var onDeletedCalled = false
        viewModel.requestDelete()
        #expect(viewModel.pendingDelete, "Алерт открыт: записей ещё нет")
        // Запись появляется после открытия алерта — pre-check кеш уже не
        // актуален, failure придет из deleteExercise.
        try await addEntry(repository, exercise: exercise)
        let linkedIds = await firstLinkedIds(of: repository)
        try #require(linkedIds.contains(exerciseId), "Запись создана: id в pre-check-потоке")

        viewModel.confirmDelete { onDeletedCalled = true }
        try await waitUntil(
            { viewModel.deleteError === DeleteExerciseError.HasLinkedEntries.shared },
            "Снекбар HasLinkedEntries после failure"
        )
        #expect(!onDeletedCalled, "onDeleted при провале не вызывается")

        viewModel.onErrorShown()
        #expect(viewModel.deleteError == nil, "onErrorShown сбрасывает one-shot снекбар")
    }
}
