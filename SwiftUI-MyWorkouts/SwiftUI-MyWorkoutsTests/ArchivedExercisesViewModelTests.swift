import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `ArchivedExercisesViewModel` на in-memory репозитории ядра
/// (tasks.md 5.1, паритет `ArchivedExercisesViewModelTest.kt`): реактивные
/// списки архива обоих типов, восстановление упражнения/категории,
/// авто-выравнивание вкладки при опустошении выбранной. Реальный Room на
/// симуляторе.
@MainActor
struct ArchivedExercisesViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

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

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = ArchivedExercisesViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    private func successState(_ viewModel: ArchivedExercisesViewModel) -> ArchivedExercisesSuccessState? {
        if case let .success(state) = viewModel.uiState {
            return state
        }
        return nil
    }

    /// Вставляет пользовательское упражнение и возвращает его id.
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
        return try #require(catalog.first { $0.name == name }?.id, "Упражнение «\(name)» не появилось в каталоге")
    }

    /// Вставляет категорию и возвращает её id.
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
        let value = await FlowCollectors.firstFlowValue(of: repository.categories())
        let categories = (value as? NSArray) as? [SharedKit.Category] ?? []
        return try #require(categories.first { $0.name == name }?.id, "Категория «\(name)» не появилась")
    }

    private func archiveExercise(_ repository: RoomWorkoutDataRepository, id: Int64) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.setArchived(id: id, isArchived: true) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private func archiveCategory(_ repository: RoomWorkoutDataRepository, id: Int64) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.setCategoryArchived(id: id, isArchived: true) { _, error in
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
    /// stateIn initialValue = Loading).
    @Test("До первых эмиссий репозитория состояние — Loading")
    func initialStateIsLoadingBeforeFirstEmission() {
        let viewModel = ArchivedExercisesViewModel(
            repository: makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        guard case .loading = viewModel.uiState else {
            Issue.record("Ожидался Loading, получено: \(viewModel.uiState)")
            return
        }
    }

    /// Архивные упражнение и категория попадают в Success реактивно
    /// (паритет archivedExercises/archivedCategories — не разовые снимки).
    @Test("После эмиссий состояние — Success с архивными списками обоих типов")
    func successAfterEmissionContainsArchivedLists() async throws {
        let repository = makeRepository()
        let exerciseId = try await addCustomExercise(repository, name: "Архивное упражнение", category: "PUSH")
        try await archiveExercise(repository, id: exerciseId)
        let categoryId = try await addCategory(repository, name: "Архивная категория", colorArgb: Int32(bitPattern: 0xFFE0_40FB))
        try await archiveCategory(repository, id: categoryId)

        let viewModel = ArchivedExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.exercises.contains { $0.id == exerciseId }
                    && state.categories.contains { $0.id == categoryId }
            },
            "Состояние Success с архивными упражнением и категорией"
        )
        let state = try #require(successState(viewModel))
        #expect(state.selectedTab == .exercises, "Вкладка по умолчанию — «Упражнения»")
    }

    // MARK: - Восстановление

    /// unarchive восстанавливает упражнение: оно уходит из архива и
    /// возвращается в каталог реактивно (паритет unarchive).
    @Test("unarchive возвращает упражнение в каталог и убирает из архива")
    func unarchiveReturnsExerciseToCatalog() async throws {
        let repository = makeRepository()
        let exerciseId = try await addCustomExercise(repository, name: "Восстановимое упражнение", category: "PULL")
        try await archiveExercise(repository, id: exerciseId)

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ArchivedExercisesViewModel(repository: repository, analyticsProvider: analytics)
        try await waitUntil(
            { successState(viewModel)?.exercises.contains { $0.id == exerciseId } ?? false },
            "Упражнение в реактивном архиве"
        )

        viewModel.unarchive(id: exerciseId)

        try await waitUntil(
            { !(successState(viewModel)?.exercises.contains { $0.id == exerciseId } ?? true) },
            "Упражнение исчезло из реактивного архива"
        )
        let catalog = await firstCatalog(of: repository)
        #expect(catalog.contains { $0.id == exerciseId }, "Упражнение вернулось в каталог")
        #expect(analytics.hasUserAction(.UNARCHIVE), "Восстановление — user_action UNARCHIVE")
    }

    /// unarchiveCategory восстанавливает категорию из архива (паритет
    /// unarchiveCategory, custom-categories).
    @Test("unarchiveCategory возвращает категорию из архива")
    func unarchiveCategoryReturnsCategory() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(repository, name: "Восстановимая категория", colorArgb: Int32(bitPattern: 0xFF69_F0AE))
        try await archiveCategory(repository, id: categoryId)

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ArchivedExercisesViewModel(repository: repository, analyticsProvider: analytics)
        try await waitUntil(
            { successState(viewModel)?.categories.contains { $0.id == categoryId } ?? false },
            "Категория в реактивном архиве"
        )

        viewModel.unarchiveCategory(id: categoryId)

        try await waitUntil(
            { !(successState(viewModel)?.categories.contains { $0.id == categoryId } ?? true) },
            "Категория исчезла из реактивного архива"
        )
        #expect(analytics.hasUserAction(.UNARCHIVE_CATEGORY), "Восстановление категории — user_action UNARCHIVE_CATEGORY")
    }

    // MARK: - Вкладки

    /// selectTab переключает вкладку архива (паритет selectTab + аналитика
    /// SELECT_CATEGORIES_TAB).
    @Test("selectTab переключает вкладку архива")
    func selectTabSwitchesTab() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(repository, name: "Категория архива", colorArgb: Int32(bitPattern: 0xFFE0_40FB))
        try await archiveCategory(repository, id: categoryId)

        let analytics = RecordingAnalyticsProvider()
        let viewModel = ArchivedExercisesViewModel(repository: repository, analyticsProvider: analytics)
        try await waitUntil(
            { successState(viewModel)?.categories.contains { $0.id == categoryId } ?? false },
            "Архив загружен"
        )

        viewModel.selectTab(tab: .categories)

        let state = try #require(successState(viewModel))
        #expect(state.selectedTab == .categories, "Выбранная вкладка отражена в Success")
        #expect(analytics.hasUserAction(.SELECT_CATEGORIES_TAB), "Выбор вкладки — user_action")
    }

    /// При опустошении выбранной вкладки авто-выбор переключается на
    /// оставшуюся непустую (паритет combine-выравнивания в uiState).
    @Test("Опустошение вкладки упражнений переключает выбор на непустые категории")
    func emptyingSelectedTabAlignsToRemainingNonEmpty() async throws {
        let repository = makeRepository()
        let exerciseId = try await addCustomExercise(repository, name: "Единственное архивное", category: "PUSH")
        try await archiveExercise(repository, id: exerciseId)
        let categoryId = try await addCategory(repository, name: "Остаточная категория", colorArgb: Int32(bitPattern: 0xFFFF_D740))
        try await archiveCategory(repository, id: categoryId)

        let viewModel = ArchivedExercisesViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.exercises.contains { $0.id == exerciseId }
                    && state.categories.contains { $0.id == categoryId }
            },
            "Архив обоих типов загружен"
        )
        viewModel.selectTab(tab: .exercises)

        viewModel.unarchive(id: exerciseId)

        try await waitUntil(
            {
                guard let state = successState(viewModel) else { return false }
                return state.selectedTab == .categories
                    && !state.exercises.contains { $0.id == exerciseId }
            },
            "Вкладка автоматически выровнялась на непустую «Категории»"
        )
    }
}
