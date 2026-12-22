import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `ExerciseCreateViewModel` на in-memory репозитории ядра
/// (tasks.md 5.1, паритет `ExerciseCreateViewModelTest.kt`): валидация
/// canSave, иконка-номер в hasUnsavedChanges и сохранении, сброс isSaveError
/// вводом, реактивная проверка исхода сохранения (бокс kotlin.Result
/// непрозрачен — DatabaseInteropSmokeTests.swift:44-48), edit-режим —
/// предзаполнение suspend getExercise, гейт canSave через diff черновика,
/// updateExercise без дубля.
@MainActor
struct ExerciseCreateViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    /// Создаёт пользовательское упражнение в каталоге (фикстура edit-тестов:
    /// категория PUSH — стандартная, комментарий — непустой для diff-а).
    private func seedExercise(
        _ repository: RoomWorkoutDataRepository,
        name: String,
        measuredBy: ExerciseMeasuredBy,
        iconNumber: Int? = nil
    ) async {
        let exercise = Exercise(
            id: 0,
            name: name,
            category: "PUSH",
            isCustom: true,
            comment: "Локти вдоль корпуса",
            createdAt: 1000,
            measuredBy: measuredBy,
            isArchived: false,
            iconNumber: iconNumber.map { KotlinInt(int: Int32($0)) }
        )
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            repository.addExercise(exercise: exercise) { _, _ in continuation.resume() }
        }
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = ExerciseCreateViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    // MARK: - Начальное состояние

    /// Начальное состояние: поля пустые, режим создания, REPS по умолчанию,
    /// сохранение недоступно (паритет initial state create-режима).
    @Test("Начальное состояние: canSave false, режим создания, REPS по умолчанию")
    func initialStateDisablesSave() {
        let viewModel = ExerciseCreateViewModel(
            repository: TestRepositories.makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        #expect(viewModel.uiState.name == nil, "Название не тронуто")
        #expect(viewModel.uiState.categoryName == nil, "Категория не выбрана")
        #expect(viewModel.uiState.measuredBy === ExerciseMeasuredBy.reps, "Дефолт REPS")
        #expect(!viewModel.uiState.isEditMode, "По умолчанию — режим создания")
        #expect(!viewModel.uiState.canSave, "Без названия и категории сохранение недоступно")
        #expect(!viewModel.uiState.hasUnsavedChanges, "Пустая форма — нет несохранённых изменений")
    }

    /// exerciseId != -1 включает isEditMode; отсутствие упражнения с таким
    /// id — подсказка «упражнение недоступно» и disabled Save (Decision 5,
    /// паритет getExercise → isExerciseMissing Android-VM).
    @Test("Отсутствующее упражнение включает isExerciseMissing и гасит canSave")
    func missingExerciseDisablesSave() async throws {
        let repository = TestRepositories.makeRepository()
        let viewModel = ExerciseCreateViewModel(
            repository: repository,
            exerciseId: 42,
            analyticsProvider: NoopAnalyticsProvider()
        )

        #expect(viewModel.uiState.isEditMode, "isEditMode — по exerciseId маршрута")
        try await waitUntil(
            { viewModel.uiState.isExerciseMissing },
            "Отсутствие упражнения выставляет isExerciseMissing"
        )
        #expect(!viewModel.uiState.canSave, "Без оригинала сохранение недоступно")
    }

    // MARK: - Edit-режим (edit-delete-exercise)

    /// suspend getExercise предзаполняет поля формы оригиналом (успех
    /// развёрнутого Result приходит значением — паттерн
    /// AppDataViewModel.swift:507, паритет prefillState Android-VM).
    @Test("Edit-режим предзаполняет поля формы значениями упражнения")
    func editModePrefillsFormFromOriginal() async throws {
        let repository = TestRepositories.makeRepository()
        await seedExercise(
            repository,
            name: "Отжимания на брусьях",
            measuredBy: ExerciseMeasuredBy.time,
            iconNumber: 4
        )
        let created = try #require(
            await firstCatalog(of: repository).first { $0.name == "Отжимания на брусьях" },
            "Упражнение появилось в каталоге"
        )

        let viewModel = ExerciseCreateViewModel(
            repository: repository,
            exerciseId: created.id,
            analyticsProvider: NoopAnalyticsProvider()
        )

        try await waitUntil(
            { viewModel.uiState.name == "Отжимания на брусьях" },
            "Оригинал предзаполняет форму (name)"
        )
        #expect(viewModel.uiState.categoryName == "PUSH", "Категория предзаполнена")
        #expect(viewModel.uiState.measuredBy === ExerciseMeasuredBy.time, "Тип измерения предзаполнен")
        #expect(viewModel.uiState.comment == "Локти вдоль корпуса", "Комментарий предзаполнен")
        #expect(viewModel.uiState.iconNumber == 4, "Иконка-номер предзаполнена")
        #expect(!viewModel.uiState.hasChanges, "После предзаполнения diff с оригиналом пуст")
        #expect(!viewModel.uiState.canSave, "Без изменений сохранение недоступно (паритет canSave)")
    }

    /// canSave в edit-режиме гейтится diff-ом черновика с оригиналом:
    /// правка включает сохранение, возврат к исходному значению гасит
    /// (паритет updateState Android-VM).
    @Test("canSave в edit-режиме гейтится diff-ом черновика с оригиналом")
    func editModeCanSaveGatedByDraftDiff() async throws {
        let repository = TestRepositories.makeRepository()
        await seedExercise(repository, name: "Отжимания на брусьях", measuredBy: ExerciseMeasuredBy.reps)
        let created = try #require(
            await firstCatalog(of: repository).first { $0.name == "Отжимания на брусьях" },
            "Упражнение появилось в каталоге"
        )
        let viewModel = ExerciseCreateViewModel(
            repository: repository,
            exerciseId: created.id,
            analyticsProvider: NoopAnalyticsProvider()
        )

        try await waitUntil(
            { viewModel.uiState.name == "Отжимания на брусьях" && !viewModel.uiState.hasChanges },
            "Форма предзаполнена, diff с оригиналом пуст"
        )

        viewModel.onCommentChange(text: "Другой комментарий")
        #expect(viewModel.uiState.hasChanges, "Правка поля даёт diff с оригиналом")
        #expect(viewModel.uiState.canSave, "Изменённая форма доступна сохранению")

        viewModel.onCommentChange(text: "Локти вдоль корпуса")
        #expect(!viewModel.uiState.hasChanges, "Возврат к исходному значению гасит diff")
        #expect(!viewModel.uiState.canSave, "Форма без изменений недоступна сохранению")
    }

    /// save edit-режима идёт через updateExercise: дубля в каталоге нет,
    /// правки сохранены, isCustom/createdAt/иконка оригинала сохранены
    /// (паритет save edit-ветки Android-VM).
    @Test("save edit-режима обновляет упражнение без дубля, сохраняя createdAt")
    func editSaveUpdatesOriginalWithoutDuplicate() async throws {
        let repository = TestRepositories.makeRepository()
        await seedExercise(repository, name: "Отжимания на брусьях", measuredBy: ExerciseMeasuredBy.reps, iconNumber: 4)
        let catalogBefore = await firstCatalog(of: repository)
        let created = try #require(
            catalogBefore.first { $0.name == "Отжимания на брусьях" },
            "Упражнение появилось в каталоге"
        )
        let viewModel = ExerciseCreateViewModel(
            repository: repository,
            exerciseId: created.id,
            analyticsProvider: NoopAnalyticsProvider()
        )

        try await waitUntil(
            { viewModel.uiState.name == "Отжимания на брусьях" && !viewModel.uiState.hasChanges },
            "Форма предзаполнена, diff с оригиналом пуст"
        )

        viewModel.onNameChange(text: "Отжимания на брусьях с весом")
        var onSavedCalled = false
        var savedId: Int64?
        viewModel.save { id in
            onSavedCalled = true
            savedId = id
        }

        try await waitUntil(
            { onSavedCalled },
            "Успешное сохранение вызывает onSaved (навигация назад)"
        )
        #expect(savedId == created.id, "Edit-save возвращает id оригинала (design D5)")
        let catalogAfter = await firstCatalog(of: repository)
        #expect(catalogAfter.count == catalogBefore.count, "updateExercise не создаёт дубль в каталоге")
        let updated = try #require(
            catalogAfter.first { $0.id == created.id },
            "Оригинал остался в каталоге под своим id"
        )
        #expect(updated.name == "Отжимания на брусьях с весом", "Правка названия сохранена")
        #expect(updated.isCustom, "isCustom оригинала сохранён")
        #expect(updated.createdAt == created.createdAt, "createdAt оригинала не перетирается")
        let iconNumber = try #require(updated.iconNumber, "Иконка-номер должна быть сохранена")
        #expect(iconNumber.intValue == 4, "Иконка-номер оригинала сохранена")
    }

    // MARK: - Валидация canSave

    /// canSave требует непустое (после trim) название и выбранную категорию
    /// (паритет canSave ExerciseCreateUiState).
    @Test("canSave требует непустое название и выбранную категорию")
    func canSaveRequiresNameAndCategory() {
        let viewModel = ExerciseCreateViewModel(
            repository: TestRepositories.makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        viewModel.onNameChange(text: "Жим лёжа")
        #expect(!viewModel.uiState.canSave, "Без категории — canSave false")

        viewModel.onCategoryChange(category: "PUSH")
        #expect(viewModel.uiState.canSave, "Название + категория — canSave true")

        viewModel.onNameChange(text: "   ")
        #expect(!viewModel.uiState.canSave, "Blank-название блокирует сохранение")
    }

    /// Смена типа измерения обновляет состояние и сбрасывает ошибку
    /// сохранения (паритет onMeasuredByChange).
    @Test("Смена типа измерения обновляет состояние и сбрасывает ошибку сохранения")
    func measuredByChangeUpdatesStateAndResetsSaveError() {
        let viewModel = ExerciseCreateViewModel(
            repository: TestRepositories.makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )
        viewModel.uiState = ExerciseCreateUiState(isSaveError: true) // тестовый seam: см. inputResetsSaveErrorAfterFailure

        viewModel.onMeasuredByChange(measuredBy: ExerciseMeasuredBy.time)

        #expect(viewModel.uiState.measuredBy === ExerciseMeasuredBy.time, "Тип измерения выбран")
        #expect(!viewModel.uiState.isSaveError, "Ввод сбрасывает isSaveError")
    }

    /// Выбор иконки-номера учитывается в hasUnsavedChanges (паритет
    /// «Изменение иконки учитывается в hasUnsavedChanges»).
    @Test("Выбор иконки-номера учитывается в hasUnsavedChanges")
    func iconNumberCountsAsUnsavedChanges() {
        let viewModel = ExerciseCreateViewModel(
            repository: TestRepositories.makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        viewModel.onIconNumberChange(iconNumber: 3)

        #expect(viewModel.uiState.iconNumber == 3, "Иконка-номер выбрана")
        #expect(viewModel.uiState.hasUnsavedChanges, "Изменение иконки — несохранённые изменения")
    }

    /// Каждый колбэк ввода сбрасывает isSaveError (паритет «Ввод после
    /// неуспешного сохранения скрывает ошибку»; провал выставляется тестовым
    /// seam'ом — addExercise не имеет естественного failure-пути из iOS).
    @Test("Ввод после неуспешного сохранения сбрасывает isSaveError")
    func inputResetsSaveErrorAfterFailure() {
        let viewModel = ExerciseCreateViewModel(
            repository: TestRepositories.makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        viewModel.uiState = ExerciseCreateUiState(isSaveError: true) // тестовый seam (rebuild state)
        viewModel.onNameChange(text: "Название")
        #expect(!viewModel.uiState.isSaveError, "Ввод названия сбрасывает isSaveError")

        viewModel.uiState = ExerciseCreateUiState(isSaveError: true)
        viewModel.onIconNumberChange(iconNumber: nil)
        #expect(!viewModel.uiState.isSaveError, "Сброс иконки сбрасывает isSaveError")
    }

    // MARK: - Сохранение

    /// Валидная форма: addExercise создаёт пользовательское упражнение с
    /// иконкой-номером, вызывается onSaved (паритет save create-ветки;
    /// исход проверяется реактивно — в каталоге появилось упражнение).
    @Test("save валидной формы создаёт пользовательское упражнение с иконкой и вызывает onSaved")
    func saveValidFormCreatesCustomExerciseWithIcon() async throws {
        let repository = TestRepositories.makeRepository()
        let analytics = RecordingAnalyticsProvider()
        let viewModel = ExerciseCreateViewModel(repository: repository, analyticsProvider: analytics)

        viewModel.onNameChange(text: "Иконочное упражнение")
        viewModel.onCategoryChange(category: "PUSH")
        viewModel.onIconNumberChange(iconNumber: 7)
        #expect(viewModel.uiState.canSave, "Форма валидна")

        var onSavedCalled = false
        var savedId: Int64?
        viewModel.save { id in
            onSavedCalled = true
            savedId = id
        }

        try await waitUntil(
            { onSavedCalled },
            "Успешное сохранение вызывает onSaved (навигация назад)"
        )
        let catalog = await firstCatalog(of: repository)
        let saved = try #require(
            catalog.first { $0.name == "Иконочное упражнение" },
            "Упражнение появилось в реактивном каталоге"
        )
        #expect(savedId == saved.id, "Create-save возвращает id вставки (design D5)")
        #expect(saved.isCustom, "Созданное упражнение — пользовательское")
        let iconNumber = try #require(saved.iconNumber, "Иконка-номер должна быть сохранена")
        #expect(iconNumber.intValue == 7, "Иконка-номер сохранена")
        #expect(saved.category == "PUSH", "Категория сохранена")
        #expect(analytics.hasUserAction(.CREATE), "Создание — user_action CREATE")
    }

    /// canSave false — save не вызывает onSaved и не трогает репозиторий
    /// (guard паритета save).
    @Test("save при невалидной форме не вызывает onSaved")
    func saveWithInvalidFormDoesNotCallOnSaved() async throws {
        let repository = TestRepositories.makeRepository()
        let viewModel = ExerciseCreateViewModel(
            repository: TestRepositories.makeRepository(),
            analyticsProvider: NoopAnalyticsProvider()
        )

        viewModel.onNameChange(text: "Без категории")
        #expect(!viewModel.uiState.canSave, "Категория не выбрана — canSave false")

        var onSavedCalled = false
        viewModel.save { _ in onSavedCalled = true }

        // Реактивного исхода нет — даём очереди MainActor отработать.
        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(!onSavedCalled, "canSave false — сохранение не выполняется")
        #expect(!viewModel.uiState.isSaveError, "Ошибка сохранения не выставляется")

        let catalog = await firstCatalog(of: repository)
        #expect(
            !catalog.contains { $0.name == "Без категории" },
            "Репозиторий не тронут guard'ом canSave"
        )
    }

    /// Нормализация trim: сохранение бережёт имя без внешних пробелов;
    /// blank-комментарий не сохраняется (паритет draftOf).
    @Test("save нормализует название trim'ом и не сохраняет blank-комментарий")
    func saveNormalizesNameAndDropsBlankComment() async throws {
        let repository = TestRepositories.makeRepository()
        let viewModel = ExerciseCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )

        viewModel.onNameChange(text: "  Жим сидя  ")
        viewModel.onCategoryChange(category: "PUSH")
        viewModel.onCommentChange(text: "   ")

        var onSavedCalled = false
        var savedId: Int64?
        viewModel.save { id in
            onSavedCalled = true
            savedId = id
        }

        try await waitUntil(
            { onSavedCalled },
            "Нормализованная форма сохраняется успешно"
        )
        let catalog = await firstCatalog(of: repository)
        let saved = try #require(
            catalog.first { $0.name == "Жим сидя" },
            "Название сохранено без внешних пробелов"
        )
        #expect(savedId == saved.id, "Create-save возвращает id вставки (design D5)")
        #expect(saved.comment == nil, "Blank-комментарий не сохраняется (паритет draftOf)")
    }
}
