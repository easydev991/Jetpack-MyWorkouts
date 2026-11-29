import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `ExercisesViewModel` на in-memory репозитории ядра (tasks.md 5.1,
/// паритет `ExercisesViewModelTest.kt`): Loading/Success, вкладки упражнения/
/// категории, pre-check FK при удалении (снекбар `LinkedEntriesDeletionException`
/// → HasLinkedEntries без алерта), подтверждения удаления/архивации, one-shot
/// сброс ошибок. Реальный Room на симуляторе; исход suspend-вызовов ядра
/// проверяется по каналам завершения и реактивным спискам (бокс kotlin.Result
/// непрозрачен — DatabaseInteropSmokeTests.swift:44-48).
@MainActor
struct ExercisesViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    /// In-memory БД + репозиторий со стандартным набором — тест не затирает
    /// данные приложения на симуляторе (паритет DatabaseInteropSmokeTests).
    private func makeRepository() -> RoomWorkoutDataRepository {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }

    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    private func firstCategories(of repository: RoomWorkoutDataRepository) async -> [SharedKit.Category] {
        let value = await FlowCollectors.firstFlowValue(of: repository.categories())
        return (value as? NSArray) as? [SharedKit.Category] ?? []
    }

    private func firstArchived(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.archivedExercises())
        return (value as? NSArray) as? [Exercise] ?? []
    }

    private func firstArchivedCategories(of repository: RoomWorkoutDataRepository) async -> [SharedKit.Category] {
        let value = await FlowCollectors.firstFlowValue(of: repository.archivedCategories())
        return (value as? NSArray) as? [SharedKit.Category] ?? []
    }

    /// Ждёт условие на MainActor (обновления состояния приходят из
    /// Task { @MainActor } коллекторов реактивных потоков ядра).
    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = ExercisesViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    private func successState(_ viewModel: ExercisesViewModel) -> ExercisesSuccessState? {
        if case let .success(state) = viewModel.uiState {
            return state
        }
        return nil
    }

    /// Вставляет пользовательское упражнение через репозиторий и возвращает
    /// его id из реактивного каталога (исход addExercise непрозрачен —
    /// прецедент ConstraintViolationTests).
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

    /// Вставляет категорию и возвращает её id (прецедент addCustomExercise).
    @discardableResult
    private func addCategory(
        _ repository: RoomWorkoutDataRepository,
        name: String,
        colorArgb: Int32
    ) async throws -> Int64 {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.addCategory(name: name, colorArgb: colorArgb) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        let categories = await firstCategories(of: repository)
        return try #require(
            categories.first { $0.name == name }?.id,
            "Категория «\(name)» не появилась после вставки"
        )
    }

    /// Сохраняет валидную REPS-запись через репозиторий (FK-сценарий).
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
            createdAt: 1,
            modifiedAt: 1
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

    // MARK: - Состояния

    /// До первых эмиссий репозитория состояние — Loading (паритет
    /// stateIn initialValue = ExercisesUiState.Loading).
    @Test("До первых эмиссий репозитория состояние — Loading")
    func initialStateIsLoadingBeforeFirstEmission() {
        let viewModel = ExercisesViewModel(
            repository: makeRepository(),
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )

        guard case .loading = viewModel.uiState else {
            Issue.record("Ожидался Loading, получено: \(viewModel.uiState)")
            return
        }
    }

    /// После эмиссий — Success: prepopulate стандартного набора (13 упражнений,
    /// 5 категорий), вкладка «Упражнения», пустой архив, pending-состояния
    /// закрыты (паритет state_when_subscribed_then_success).
    @Test("После эмиссий состояние — Success со стандартным каталогом и категориями")
    func successAfterEmissionContainsStandardCatalog() async throws {
        let repository = makeRepository()
        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )

        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "После первых эмиссий состояние — Success"
        )
        let state = try #require(successState(viewModel), "Ожидался Success")
        #expect(state.exercises.count == 13, "Prepopulate стандартного набора — 13 упражнений")
        #expect(state.categories.count == 5, "Prepopulate стандартных категорий — 5")
        #expect(state.selectedTab == .exercises, "Вкладка по умолчанию — «Упражнения»")
        #expect(!state.hasArchived, "Пустой архив — hasArchived false")
        #expect(state.pendingDeleteId == nil, "Алерт удаления закрыт")
        #expect(state.pendingArchiveId == nil, "Алерт архивации закрыт")
        #expect(state.deleteError == nil && state.categoryDeleteError == nil, "Снекбаров нет")
        #expect(!state.archiveError && !state.categoryArchiveError, "Ошибок архивации нет")
    }

    // MARK: - Вкладки

    /// selectTab переключает вкладку экрана; выбор не персистится (паритет
    /// selectTab, custom-categories design Decision 6).
    @Test("selectTab переключает вкладку экрана на «Категории»")
    func selectTabSwitchesSelectedTab() async throws {
        let repository = makeRepository()
        let analytics = RecordingAnalyticsProvider()
        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: analytics,
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.selectTab(tab: .categories)

        let state = try #require(successState(viewModel))
        #expect(state.selectedTab == .categories, "Выбранная вкладка отражена в Success")
        #expect(analytics.hasUserAction(.SELECT_CATEGORIES_TAB), "Выбор вкладки — user_action")
    }

    // MARK: - Удаление упражнения: pre-check FK

    /// requestDelete для упражнения со связанными записями — сразу снекбар
    /// HasLinkedEntries, алерт не открывается (паритет pre-check по кешу
    /// exerciseIdsWithLinkedEntries, design Decision 8).
    @Test("requestDelete при связанных записях — снекбар HasLinkedEntries без алерта")
    func requestDeleteWithLinkedEntriesShowsSnackbarWithoutAlert() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Жим лёжа", category: "PUSH")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId }, "Упражнение в каталоге")
        try await addEntry(repository, exercise: exercise)

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success (pre-check кеши прогреты вместе с ним)"
        )

        viewModel.requestDelete(item: exercise)

        let state = try #require(successState(viewModel))
        #expect(state.pendingDeleteId == nil, "FK-риск: алерт подтверждения не открывается")
        #expect(
            state.deleteError is DeleteExerciseError.HasLinkedEntries,
            "Снекбар — причина HasLinkedEntries"
        )
    }

    /// confirmDelete удаляет упражнение без записей: pending сброшен,
    /// упражнение исчезло из реактивного каталога, снекбара нет (паритет
    /// confirmDelete_onSuccess_clearsPending_andNoError).
    @Test("confirmDelete без записей удаляет упражнение и сбрасывает pending")
    func confirmDeleteRemovesExerciseAndClearsPending() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Становая тяга", category: "PULL")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: analytics,
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestDelete(item: exercise)
        let pendingState = try #require(successState(viewModel))
        #expect(pendingState.pendingDeleteId == customId, "requestDelete открывает алерт подтверждения")

        viewModel.confirmDelete()
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.pendingDeleteId == nil && !state.exercises.contains { $0.id == customId }
            },
            "После успешного удаления pending сброшен, упражнение исчезло из каталога"
        )
        let state = try #require(successState(viewModel))
        #expect(state.deleteError == nil, "Снекбар-ошибки нет при success")
        #expect(analytics.hasUserAction(.DELETE), "Подтверждённое удаление — user_action DELETE")
    }

    /// Race-сценарий: записи появились после pre-check — реальный репозиторий
    /// возвращает LinkedEntriesDeletionException (pre-check countByExerciseId
    /// внутри ядра) → снекбар HasLinkedEntries, pending сброшен (паритет
    /// confirmDelete_onLinkedEntriesFailure_setsHasLinkedEntriesError).
    @Test("confirmDelete при FK-отказе (race) — снекбар HasLinkedEntries, AppError")
    func confirmDeleteOnLinkedEntriesFailureSetsSnackbarAndAllowsRetry() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Жим стоя", category: "PUSH")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: analytics,
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success (кеш pre-check прогрет пустым — записей ещё нет)"
        )

        viewModel.requestDelete(item: exercise)
        let pendingState = try #require(successState(viewModel))
        #expect(pendingState.pendingDeleteId == customId, "Алерт открыт: pre-check ещё не видел записей")

        // Race: запись появляется после pre-check.
        try await addEntry(repository, exercise: exercise)

        viewModel.confirmDelete()
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.pendingDeleteId == nil
                    && state.deleteError is DeleteExerciseError.HasLinkedEntries
            },
            "FK-отказ → pending сброшен, снекбар HasLinkedEntries"
        )
        #expect(analytics.hasAppError(.DELETE_EXERCISE), "Сбой удаления — событие AppError(DELETE_EXERCISE)")

        // Повторный requestDelete: кеш pre-check уже прогрелся (запись
        // появилась) — FK-риск снова перехвачен, алерт не открывается.
        viewModel.requestDelete(item: exercise)
        let retryState = try #require(successState(viewModel))
        #expect(retryState.pendingDeleteId == nil, "Повторный запрос не блокируется ошибкой и снова ловит FK")
    }

    /// onErrorShown сбрасывает пару каналов ошибок упражнения — deleteError
    /// и archiveError (one-shot семантика, паритет onErrorShown).
    @Test("onErrorShown сбрасывает снекбар-ошибки упражнения (one-shot)")
    func onErrorShownResetsExerciseErrorChannels() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Тяга в наклоне", category: "PULL")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })
        try await addEntry(repository, exercise: exercise)

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )
        viewModel.requestDelete(item: exercise)
        try await waitUntil(
            { successState(viewModel)?.deleteError != nil },
            "Снекбар HasLinkedEntries показан"
        )

        viewModel.onErrorShown()

        let state = try #require(successState(viewModel))
        #expect(state.deleteError == nil, "deleteError сброшен после показа снекбара")
        #expect(!state.archiveError, "archiveError сброшен вместе с deleteError")
    }

    /// cancelDelete закрывает алерт без удаления (паритет cancelDelete).
    @Test("cancelDelete закрывает алерт без удаления")
    func cancelDeleteClearsPendingWithoutDeleting() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Отжимания с колен", category: "PUSH")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestDelete(item: exercise)
        viewModel.cancelDelete()

        let state = try #require(successState(viewModel))
        #expect(state.pendingDeleteId == nil, "pendingDeleteId сброшен")
        #expect(state.exercises.contains { $0.id == customId }, "cancelDelete не удаляет упражнение")
    }

    // MARK: - Архивация упражнения

    /// requestArchive открывает алерт подтверждения (путь диалога по
    /// умолчанию; без dataStore opt-out недостижим, паритет pendingArchiveId).
    @Test("requestArchive открывает алерт подтверждения архивации")
    func requestArchiveOpensPendingArchiveAlert() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Брусья", category: "PUSH")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestArchive(item: exercise)

        let state = try #require(successState(viewModel))
        #expect(state.pendingArchiveId == customId, "Алерт подтверждения архивации открыт")
        #expect(!state.archiveError, "Ошибки архивации нет")
    }

    /// confirmArchive архивирует: упражнение уходит из каталога в архив
    /// реактивно, pending сброшен, hasArchived включает кнопку архива
    /// (паритет confirmArchive + exercises-archive design Decision 2).
    @Test("confirmArchive архивирует упражнение и включает hasArchived")
    func confirmArchiveArchivesExerciseAndShowsArchiveButton() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Выпады", category: "LEGS")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: analytics,
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestArchive(item: exercise)
        viewModel.confirmArchive()
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.pendingArchiveId == nil
                    && state.hasArchived
                    && !state.exercises.contains { $0.id == customId }
            },
            "После архивации: pending сброшен, hasArchived true, упражнение в архиве"
        )
        #expect(analytics.hasUserAction(.ARCHIVE), "Подтверждённая архивация — user_action ARCHIVE")

        let archived = await firstArchived(of: repository)
        #expect(archived.contains { $0.id == customId }, "Упражнение в реактивном архиве")
    }

    /// cancelArchive закрывает алерт архивации без архивации (паритет).
    @Test("cancelArchive закрывает алерт архивации без архивации")
    func cancelArchiveClearsPendingWithoutArchiving() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExercise(repository, name: "Планка", category: "CORE")
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.id == customId })

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestArchive(item: exercise)
        viewModel.cancelArchive()

        let state = try #require(successState(viewModel))
        #expect(state.pendingArchiveId == nil, "pendingArchiveId сброшен")
        #expect(state.exercises.contains { $0.id == customId }, "Упражнение осталось в каталоге")
    }

    // MARK: - Категории

    /// requestCategoryDelete для категории с упражнениями — снекбар
    /// UsedByExercises без алерта (паритет pre-check
    /// categoryNamesWithLinkedExercises; стандартная PUSH связана
    /// со стандартными упражнениями prepopulate).
    @Test("requestCategoryDelete используемой категории — снекбар UsedByExercises без алерта")
    func requestCategoryDeleteOfUsedCategoryShowsSnackbarWithoutAlert() async throws {
        let repository = makeRepository()
        let categories = await firstCategories(of: repository)
        let push = try #require(categories.first { $0.name == "PUSH" }, "Стандартная категория PUSH не найдена")

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestCategoryDelete(category: push)

        let state = try #require(successState(viewModel))
        #expect(state.pendingCategoryDeleteId == nil, "Алерт не открывается — риск пойман pre-check'ом")
        #expect(
            state.categoryDeleteError is DeleteCategoryError.UsedByExercises,
            "Снекбар — причина UsedByExercises"
        )
    }

    /// confirmCategoryDelete удаляет неиспользуемую пользовательскую
    /// категорию: pending сброшен, категория исчезла из реактивного списка
    /// (паритет confirmCategoryDelete onSuccess).
    @Test("confirmCategoryDelete удаляет неиспользуемую пользовательскую категорию")
    func confirmCategoryDeleteRemovesUnusedCategory() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(repository, name: "Пресс", colorArgb: Int32(bitPattern: 0xFFE0_40FB))
        let categories = await firstCategories(of: repository)
        let category = try #require(categories.first { $0.id == categoryId })

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: analytics,
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestCategoryDelete(category: category)
        let pendingState = try #require(successState(viewModel))
        #expect(pendingState.pendingCategoryDeleteId == categoryId, "Алерт подтверждения открыт")

        viewModel.confirmCategoryDelete()
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.pendingCategoryDeleteId == nil
                    && !state.categories.contains { $0.id == categoryId }
            },
            "Категория удалена из реактивного списка, pending сброшен"
        )
        #expect(successState(viewModel)?.categoryDeleteError == nil, "Снекбар-ошибки нет при success")
        #expect(analytics.hasUserAction(.DELETE_CATEGORY), "Подтверждённое удаление — user_action DELETE_CATEGORY")
    }

    /// confirmCategoryArchive архивирует категорию: pending сброшен,
    /// hasArchived true (паритет requestCategoryArchive/confirmCategoryArchive).
    @Test("confirmCategoryArchive архивирует категорию и включает hasArchived")
    func confirmCategoryArchiveArchivesCategory() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(repository, name: "Растяжка", colorArgb: Int32(bitPattern: 0xFF69_F0AE))

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )

        viewModel.requestCategoryArchive(id: categoryId)
        let pendingState = try #require(successState(viewModel))
        #expect(pendingState.pendingCategoryArchiveId == categoryId, "Алерт подтверждения открыт")

        viewModel.confirmCategoryArchive()
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.pendingCategoryArchiveId == nil && state.hasArchived
            },
            "Категория в архиве, hasArchived true"
        )

        let archived = await firstArchivedCategories(of: repository)
        #expect(archived.contains { $0.id == categoryId }, "Категория в реактивном архиве")
    }

    /// onCategoryErrorShown сбрасывает пару каналов ошибок категории
    /// (паритет onCategoryErrorShown).
    @Test("onCategoryErrorShown сбрасывает снекбар-ошибки категории (one-shot)")
    func onCategoryErrorShownResetsCategoryErrorChannels() async throws {
        let repository = makeRepository()
        let categories = await firstCategories(of: repository)
        let push = try #require(categories.first { $0.name == "PUSH" })

        let viewModel = ExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            crashReporter: NoopCrashReporter()
        )
        try await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false },
            "Состояние Success"
        )
        viewModel.requestCategoryDelete(category: push)
        try await waitUntil(
            { successState(viewModel)?.categoryDeleteError != nil },
            "Снекбар UsedByExercises показан"
        )

        viewModel.onCategoryErrorShown()

        let state = try #require(successState(viewModel))
        #expect(state.categoryDeleteError == nil, "categoryDeleteError сброшен")
        #expect(!state.categoryArchiveError, "categoryArchiveError сброшен вместе с deleteError")
    }
}

/// Recording-провайдер аналитики для VM-тестов (паритет
/// RecordingAnalyticsProvider Android-тестов): события копятся в списке,
/// реальный SDK не трогается. Internal — используется и другими suites
/// этого таргета (навык swift-testing, проектный: моки — в общих файлах таргета).
final class RecordingAnalyticsProvider: AnalyticsProvider {
    private(set) var events: [AnalyticsEvent] = []

    func log(event: AnalyticsEvent) {
        events.append(event)
    }

    /// Был ли зафиксирован user_action указанного типа.
    func hasUserAction(_ action: UserActionType) -> Bool {
        events.contains { event in
            if case let .UserAction(logged, _) = event {
                return logged == action
            }
            return false
        }
    }

    /// Был ли зафиксирован app_error с указанной операцией.
    func hasAppError(_ operation: AppErrorOperation) -> Bool {
        events.contains { event in
            if case let .AppError(logged, _) = event {
                return logged == operation
            }
            return false
        }
    }
}

/// Noop-репортер сбоев для VM-тестов (паритет NoopCrashReporter debug-сборки):
/// логи отбрасываются, реальный Crashlytics не трогается. Internal —
/// используется и другими suites этого таргета (моки — в общих файлах
/// таргета, навык swift-testing, проектный).
final class NoopCrashReporter: CrashReporter {
    func logException(throwable _: KotlinThrowable, message _: String?) {}
}
