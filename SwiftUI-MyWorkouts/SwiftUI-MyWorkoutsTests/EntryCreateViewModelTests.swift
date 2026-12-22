import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `EntryCreateViewModel` на in-memory репозитории ядра
/// (tasks.md 4.1, паритет `EntryCreateViewModelTest.kt` в create-режиме):
/// валидация полей (canSave), санитайзинг ввода, сохранение записи через
/// валидатор ядра (EntryValidator внутри repository.addEntry), сброс
/// isSaveError при вводе. Review-счётчики не дублируются: планирование
/// подменяется recording-замыканием — процессовые хранилища
/// AppDependencies тест не трогает.
@MainActor
struct EntryCreateViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    private func firstEntries(of repository: RoomWorkoutDataRepository) async -> [EntryListItem] {
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem] ?? []
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: Comment,
        timeout: TimeInterval = EntryCreateViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), message)
    }

    // MARK: - Валидация полей (canSave)

    /// Начальное состояние: префилл подходов «1», упражнение не выбрано —
    /// сохранение недоступно (паритет initial_state_should_load_catalog_…).
    @Test("Начальное состояние без упражнения блокирует сохранение: подходы «1», вес «0»")
    func initialStateWithoutExerciseDisablesSave() {
        let viewModel = EntryCreateViewModel(
            repository: TestRepositories.makeRepository(),
            planReviewMilestone: {}
        )

        #expect(viewModel.uiState.setsText == "1", "Подходы предзаполняются единицей")
        #expect(viewModel.uiState.weightText == "0", "Вес по умолчанию «0» — без доп. веса")
        #expect(viewModel.uiState.selectedExercise == nil, "Упражнение не выбрано")
        #expect(!viewModel.uiState.isEditMode, "По умолчанию — режим создания")
        #expect(!viewModel.uiState.canSave, "Без упражнения сохранение недоступно")
    }

    /// REPS-упражнение: без повторов canSave false, с повторами — true;
    /// пустые подходы блокируют сохранение (паритет can_save_when_reps_*).
    @Test("REPS-упражнение требует повторов и непустых подходов для сохранения")
    func repsExerciseRequiresRepsAndSetsForSave() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: {}
        )

        viewModel.onExerciseChange(exercise: exercise)
        #expect(!viewModel.uiState.canSave, "REPS без повторов — canSave false")

        viewModel.onRepsChange(text: "10")
        #expect(viewModel.uiState.canSave, "REPS с повторами — canSave true")

        viewModel.onSetsChange(text: "")
        #expect(!viewModel.uiState.canSave, "Пустые подходы — canSave false")
    }

    /// TIME-упражнение: без длительности canSave false, с длительностью — true
    /// (паритет can_save_when_time_*).
    @Test("TIME-упражнение требует длительности для сохранения")
    func timeExerciseRequiresDurationForSave() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.time },
            "В стандартном наборе нет TIME-упражнения"
        )
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: {}
        )

        viewModel.onExerciseChange(exercise: exercise)
        #expect(!viewModel.uiState.canSave, "TIME без длительности — canSave false")

        viewModel.onDurationChange(durationSec: 20)
        #expect(viewModel.uiState.canSave, "TIME с длительностью — canSave true")
    }

    /// Смена типа измерения стирает типозависимое поле; смена в пределах
    /// одного типа сохраняет введённое значение (паритет
    /// on_exercise_change_when_switching_reps_to_time_*).
    @Test("Смена типа измерения стирает типозависимое поле, смена внутри типа сохраняет значение")
    func exerciseChangeAcrossTypesResetsTypeField() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let repsExercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let timeExercises = catalog.filter { $0.measuredBy === ExerciseMeasuredBy.time }
        let firstTime = try #require(timeExercises.first, "Нет TIME-упражнения")
        let secondTime = try #require(
            timeExercises.count > 1 ? timeExercises[1] : nil,
            "В стандартном наборе меньше двух TIME-упражнений"
        )
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: {}
        )

        viewModel.onExerciseChange(exercise: repsExercise)
        viewModel.onRepsChange(text: "10")
        viewModel.onExerciseChange(exercise: firstTime)
        #expect(viewModel.uiState.repsText == "", "Смена типа измерения стирает повторы")
        #expect(viewModel.uiState.durationSec == nil, "Длительность не выбрана")

        viewModel.onDurationChange(durationSec: 25)
        viewModel.onExerciseChange(exercise: secondTime)
        #expect(
            viewModel.uiState.durationSec == 25,
            "Смена в пределах одного типа сохраняет значение"
        )
    }

    /// Санитайзеры: нецифровые символы и ведущие нули отбрасываются;
    /// вес — десятичный ввод с нормализацией запятой и одной точкой
    /// (паритет on_sets/on_reps/on_weight_change_should_sanitize).
    @Test("Санитайзеры ввода отбрасывают нецифровые символы и ведущие нули, вес нормализует запятую")
    func inputSanitizersDropNonDigitsAndLeadingZeros() {
        let viewModel = EntryCreateViewModel(
            repository: TestRepositories.makeRepository(),
            planReviewMilestone: {}
        )

        viewModel.onSetsChange(text: "0a1#2")
        #expect(viewModel.uiState.setsText == "12")

        viewModel.onSetsChange(text: "007")
        #expect(viewModel.uiState.setsText == "7")

        viewModel.onRepsChange(text: "0a1#2")
        #expect(viewModel.uiState.repsText == "12")

        viewModel.onWeightChange(text: "000.5")
        #expect(viewModel.uiState.weightText == "0.5")

        viewModel.onWeightChange(text: "1,25")
        #expect(viewModel.uiState.weightText == "1.25")

        viewModel.onWeightChange(text: "12.3.4")
        #expect(viewModel.uiState.weightText == "12.34")

        viewModel.onWeightChange(text: "00")
        #expect(viewModel.uiState.weightText == "0")
    }

    // MARK: - Сохранение через валидатор ядра

    /// Валидная запись: addEntry проходит валидатор ядра, запись появляется
    /// в реактивном списке, вызывается onSaved и review-планирование
    /// (паритет save_when_valid_reps_entry_then_calls_add_entry_and_on_saved).
    @Test("Сохранение валидной записи проходит валидатор, вызывает onSaved и review-планирование")
    func saveValidEntryPersistsAndCompletesFlow() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let planCounter = PlanCounter()
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: { planCounter.count += 1 }
        )

        viewModel.onExerciseChange(exercise: exercise)
        viewModel.onSetsChange(text: "3")
        viewModel.onRepsChange(text: "10")

        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }

        try await waitUntil(
            { onSavedCalled },
            "Успешное сохранение вызывает onSaved (навигация назад)"
        )
        #expect(planCounter.count == 1, "Review-планирование вызвано после создания")

        let items = await firstEntries(of: repository)
        #expect(items.count == 1, "Запись сохранена через репозиторий")
        let saved = try #require(items.first)
        #expect(saved.exerciseName == exercise.name, "Запись привязана к выбранному упражнению")
        #expect(saved.sets == 3, "Подходы сохранены как введены")
        let reps = try #require(saved.reps, "Повторы должны быть записаны")
        #expect(reps.intValue == 10, "Повторы сохранены как введены")
    }

    /// canSave пропускает состояние, которое валидатор ядра отклоняет
    /// (повторы 0): onSaved и review-планирование не вызываются,
    /// выставляется isSaveError (паритет save_when_repository_fails_*).
    @Test("Запись, отклонённая валидатором ядра, выставляет isSaveError без onSaved и review")
    func saveRejectedByCoreValidatorSetsSaveError() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let planCounter = PlanCounter()
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: { planCounter.count += 1 }
        )

        viewModel.onExerciseChange(exercise: exercise)
        viewModel.onRepsChange(text: "10")
        // Тестовый seam: sanitizeNumber не даёт ввести «0» через handler,
        // публикуем состояние напрямую (rebuild целого state — let-модель):
        // canSave пропустит (парсер вернёт 0), EntryValidator отклонит
        // (INVALID_REPS). Дата/момент фиксированы — в save не участвуют.
        viewModel.uiState = EntryCreateUiState(
            selectedExercise: exercise,
            repsText: "0",
            date: LocalDate(year: 2024, month: 6, day: 1),
            openMomentMillis: 0
        )
        try #require(viewModel.uiState.canSave, "canSave считает форму валидной")

        viewModel.save { Issue.record("onSaved не должен вызываться при провале валидации") }

        try await waitUntil(
            { viewModel.uiState.isSaveError },
            "Провал валидации ядра — isSaveError true"
        )
        #expect(planCounter.count == 0, "Review не планируется при провале сохранения")
        let items = await firstEntries(of: repository)
        #expect(items.isEmpty, "Отклонённая запись не должна попасть в БД")
    }

    /// Ввод после провала сбрасывает isSaveError (паритет
    /// on_reps_change сброс в каждом handler'е).
    @Test("Ввод после провала сохранения сбрасывает isSaveError")
    func inputResetsSaveErrorAfterFailure() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: {}
        )

        viewModel.onExerciseChange(exercise: exercise)
        viewModel.onRepsChange(text: "10")
        // Тестовый seam (rebuild целого state — let-модель): репа «0»
        // недостижима через санитайзер handler'а.
        viewModel.uiState = EntryCreateUiState(
            selectedExercise: exercise,
            repsText: "0",
            date: LocalDate(year: 2024, month: 6, day: 1),
            openMomentMillis: 0
        )
        viewModel.save { Issue.record("Сохранение должно быть отклонено валидатором") }
        try await waitUntil(
            { viewModel.uiState.isSaveError },
            "Фиксация провала сохранения"
        )

        viewModel.onRepsChange(text: "8")
        #expect(!viewModel.uiState.isSaveError, "Ввод сбрасывает isSaveError")
        #expect(viewModel.uiState.canSave, "После сброса ошибок форма валидна")
        #expect(viewModel.uiState.repsText == "8", "Введённое значение сохранено")
    }

    /// Счётчик вызовов review-seam (планирование подменено замыканием —
    /// процессовые хранилища счётчиков тест не трогает).
    private final class PlanCounter {
        var count = 0
    }
}
