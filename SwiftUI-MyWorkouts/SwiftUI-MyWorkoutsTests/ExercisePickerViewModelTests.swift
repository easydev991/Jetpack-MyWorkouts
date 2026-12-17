import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `ExercisePickerViewModel` и связки координатора выбора
/// упражнения с формой записи (tasks.md 5.1, паритет
/// `ExercisePickerViewModelTest.kt`): фильтрация каталога по подстроке,
/// сброс состояния у нового инстанса (design D1), галочка текущего выбора
/// (D4), мостик onPick → `EntryCreateViewModel.onExercisePicked`.
@MainActor
struct ExercisePickerViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: Comment,
        timeout: TimeInterval = ExercisePickerViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), message)
    }

    // MARK: - Фильтрация по подстроке

    /// Поисковый запрос фильтрует каталог по подстроке названия (паритет
    /// on_query_change_filters): остаются только совпадающие упражнения.
    @Test("Запрос фильтрует каталог по подстроке названия")
    func queryFiltersCatalogBySubstring() async throws {
        let repository = TestRepositories.makeRepository()
        let viewModel = ExercisePickerViewModel(repository: repository)
        try await waitUntil(
            { viewModel.isLoaded && !viewModel.exercises.isEmpty },
            "Каталог загружен реактивно"
        )
        let fullCount = viewModel.exercises.count
        try #require(fullCount > 1, "В стандартном наборе больше одного упражнения")

        viewModel.onQueryChange(text: "жим")
        try await waitUntil(
            {
                !viewModel.exercises.isEmpty
                    && viewModel.exercises.count < fullCount
                    && viewModel.exercises.allSatisfy {
                        $0.name.lowercased().contains("жим")
                    }
            },
            "Список сузился до совпадений с подстрокой «жим»"
        )
        #expect(viewModel.query == "жим", "Запрос хранится в состоянии")
    }

    // MARK: - Сброс у нового инстанса (design D1)

    /// Новый инстанс VM — новый экран в стеке: запрос пуст, каталог полный
    /// (паритет design D1: сброс = новая инстанция).
    @Test("Новый инстанс ViewModel сбрасывает запрос и показывает полный каталог")
    func newInstanceResetsQuery() async throws {
        let repository = TestRepositories.makeRepository()
        let first = ExercisePickerViewModel(repository: repository)
        try await waitUntil(
            { first.isLoaded && !first.exercises.isEmpty },
            "Каталог первого инстанса загружен"
        )
        let fullCount = first.exercises.count
        first.onQueryChange(text: "жим")
        try await waitUntil(
            { !first.exercises.isEmpty && first.exercises.count < fullCount },
            "Первый инстанс отфильтрован"
        )

        let second = ExercisePickerViewModel(repository: repository)
        try await waitUntil(
            { second.isLoaded && second.exercises.count == fullCount },
            "Новый инстанс показывает полный каталог"
        )
        #expect(second.query == "", "Новый инстанс начинает с пустым запросом")
    }

    // MARK: - Галочка текущего выбора (design D4)

    /// initialSelectedId фиксируется в состоянии — галочка текущего выбора
    /// формы в списке пикера.
    @Test("initialSelectedId фиксирует выбранный id в состоянии")
    func initialSelectedIdIsKept() {
        let viewModel = ExercisePickerViewModel(
            repository: TestRepositories.makeRepository(),
            initialSelectedId: 42
        )
        #expect(viewModel.selectedExerciseId == 42, "Галочка — id текущего выбора формы")
    }

    // MARK: - Связка координатора с формой записи

    /// Пик выбирает упражнение: координатор запоминает id и доставляет его
    /// в форму через onPick → onExercisePicked (design D4).
    @Test("onPick координатора доставляет выбор в EntryCreateViewModel")
    func coordinatorPickResolvesIntoEntryForm() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first, "В стандартном наборе есть упражнения")

        let entryViewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: {}
        )
        let coordinator = ExercisePickCoordinator()
        coordinator.onPick = { entryViewModel.onExercisePicked(id: $0) }

        coordinator.pick(id: exercise.id)
        try await waitUntil(
            { entryViewModel.uiState.selectedExercise?.id == exercise.id },
            "Выбор пикера попал в форму записи"
        )
        #expect(coordinator.selectedId == exercise.id, "Координатор запомнил выбор")
    }

    /// Несуществующий id (getExercise → null/failure) поле формы не меняет
    /// (паритет getExercise → null/failure Android-VM).
    @Test("Несуществующий id пикера не меняет упражнение формы")
    func pickWithUnknownIdLeavesFieldUnchanged() async throws {
        let repository = TestRepositories.makeRepository()
        let entryViewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: {}
        )

        entryViewModel.onExercisePicked(id: 999_999)
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(
            entryViewModel.uiState.selectedExercise == nil,
            "null/failure от getExercise не меняет поле"
        )
    }
}
