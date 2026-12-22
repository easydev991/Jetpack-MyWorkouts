import Foundation
import Observation
import SharedKit

// MARK: - ViewModel

/// ViewModel экрана упражнения: создание (FAB, `exerciseId == -1`) и
/// редактирование существующего (`exerciseId != -1`, edit-delete-exercise) —
/// паритет ExerciseCreateViewModel.kt, design D3. Логика ввода и
/// нормализация (trim для name/comment — единая точка draftOf при
/// сохранении) — здесь; UI — «глупый» рендер uiState.
///
/// Edit-режим (паритет Android-VM): оригинал резолвится реактивно из
/// каталога и архива по `exerciseId` — suspend `getExercise` из Swift
/// недоступен (бокс `kotlin.Result` в ObjC-мосте opaque, значение бокса
/// «Success(...)» нераспаковываемо); не найден в обоих списках — подсказка
/// «упражнение недоступно» и disabled Save (Decision 5). `hasChanges`
/// пересчитывается после каждого изменения формы сравнением черновика с
/// оригиналом, сохранение — `repository.updateExercise` с `id`/`createdAt`/
/// `isCustom`/`isArchived` оригинала. Реактивная подписка на активные
/// категории работает в обоих режимах.
@Observable
final class ExerciseCreateViewModel {
    /// Id отсутствующего упражнения — режим создания (паритет
    /// `Screen.ExerciseCreate.NO_EXERCISE_ID`).
    static let noExerciseId: Int64 = -1

    /// UI State экрана: состояние ввода формы. Сеттер — тестовый seam:
    /// провал сохранения недостижим через естественные пути (экран читает
    /// состояние, мутирует только VM; паритет EntryCreateViewModel).
    var uiState: ExerciseCreateUiState

    private let repository: RoomWorkoutDataRepository
    private let analyticsProvider: AnalyticsProvider
    private let nowProvider: () -> Int64
    private let exerciseId: Int64

    /// Загруженное упражнение edit-режима: `nil` — режим создания или
    /// упражнение не найдено (паритет originalExercise Android-VM).
    private var originalExercise: Exercise?

    private let categoriesCollector = ReactiveFlowCollector()

    /// Реактивные списки резолва оригинала edit-режима: активный каталог,
    /// затем архив (exercises-archive §8.5 — без фильтра архива).
    private let activeCatalogCollector = ReactiveFlowCollector()
    private let archivedCatalogCollector = ReactiveFlowCollector()

    private var activeCatalog: [Exercise] = []
    private var archivedCatalog: [Exercise] = []
    private var activeCatalogLoaded = false
    private var archivedCatalogLoaded = false

    /// Оригинал резолвнут (успешно или «не найден») — последующие эмиссии
    /// списков предзаполнение не трогают (снимок актуален всю сессию правки,
    /// паритет Android-VM).
    private var hasResolvedOriginal = false

    init(
        repository: RoomWorkoutDataRepository,
        exerciseId: Int64 = ExerciseCreateViewModel.noExerciseId,
        analyticsProvider: AnalyticsProvider,
        nowProvider: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.repository = repository
        self.exerciseId = exerciseId
        self.analyticsProvider = analyticsProvider
        self.nowProvider = nowProvider
        self.uiState = ExerciseCreateUiState(isEditMode: exerciseId != ExerciseCreateViewModel.noExerciseId)

        // Реактивная подписка на активные категории (custom-categories,
        // этап 8): категории, созданные в другой сессии, появляются в
        // дропдауне без пересоздания экрана.
        categoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.uiState = rebuild(
                availableCategories: (value as? NSArray) as? [SharedKit.Category] ?? []
            )
        }
        repository.categories().collect(collector: categoriesCollector) { _ in }

        // Edit-режим: реактивный резолв оригинала из каталога и архива по id
        // маршрута (suspend `getExercise` из Swift недоступен — бокс
        // `kotlin.Result` opaque). Не найден при обоих загруженных списках —
        // подсказка «упражнение недоступно» + disabled Save (Decision 5).
        if exerciseId != Self.noExerciseId {
            activeCatalogCollector.onValue = { [weak self] value in
                guard let self else { return }
                self.activeCatalog = (value as? NSArray) as? [Exercise] ?? []
                self.activeCatalogLoaded = true
                tryResolveOriginal()
            }
            repository.exercises(query: "").collect(collector: activeCatalogCollector) { _ in }
            archivedCatalogCollector.onValue = { [weak self] value in
                guard let self else { return }
                self.archivedCatalog = (value as? NSArray) as? [Exercise] ?? []
                self.archivedCatalogLoaded = true
                tryResolveOriginal()
            }
            repository.archivedExercises().collect(collector: archivedCatalogCollector) { _ in }
        }
    }

    deinit {
        categoriesCollector.isStopped = true
        activeCatalogCollector.isStopped = true
        archivedCatalogCollector.isStopped = true
    }

    // MARK: - Ввод (паритет onXChange)

    /// Rebuild целого state (let-модель, паритет Kotlin copy()): копия с
    /// переопределёнными полями; остальные — из текущего state. Аргумент
    /// без значения (`nil`) — «не менять»; Optional-поля типа (`comment`,
    /// `iconNumber`) — Double-Optional: новый вариант передаётся как
    /// `.some(значение)`.
    private func rebuild(
        name: String? = nil,
        categoryName: String? = nil,
        availableCategories: [SharedKit.Category]? = nil,
        measuredBy: ExerciseMeasuredBy? = nil,
        comment: String?? = nil,
        iconNumber: Int?? = nil,
        isSaveError: Bool? = nil,
        hasChanges: Bool? = nil,
        isExerciseMissing: Bool? = nil
    ) -> ExerciseCreateUiState {
        let current = uiState
        return ExerciseCreateUiState(
            name: name ?? current.name,
            categoryName: categoryName ?? current.categoryName,
            availableCategories: availableCategories ?? current.availableCategories,
            measuredBy: measuredBy ?? current.measuredBy,
            comment: comment ?? current.comment,
            iconNumber: iconNumber ?? current.iconNumber,
            isSaveError: isSaveError ?? current.isSaveError,
            isEditMode: current.isEditMode,
            hasChanges: hasChanges ?? current.hasChanges,
            isExerciseMissing: isExerciseMissing ?? current.isExerciseMissing
        )
    }

    /// Ввод названия; сбрасывает ошибку сохранения.
    func onNameChange(text: String) {
        uiState = rebuild(name: text, isSaveError: false)
        refreshHasChanges()
    }

    /// Выбор категории по имени; сбрасывает ошибку сохранения.
    func onCategoryChange(category: String) {
        uiState = rebuild(categoryName: category, isSaveError: false)
        refreshHasChanges()
    }

    /// Выбор типа измерения; сбрасывает ошибку сохранения.
    func onMeasuredByChange(measuredBy: ExerciseMeasuredBy) {
        uiState = rebuild(measuredBy: measuredBy, isSaveError: false)
        refreshHasChanges()
    }

    /// Ввод комментария; сбрасывает ошибку сохранения.
    func onCommentChange(text: String) {
        uiState = rebuild(comment: .some(text), isSaveError: false)
        refreshHasChanges()
    }

    /// Выбор иконки (`nil` — «Без иконки»); сбрасывает ошибку сохранения.
    func onIconNumberChange(iconNumber: Int?) {
        uiState = rebuild(iconNumber: .some(iconNumber), isSaveError: false)
        refreshHasChanges()
    }

    // MARK: - Сохранение

    /// Сохраняет форму сборщиком draftOf: в режиме редактирования —
    /// updateExercise с `id`/`createdAt`/`isCustom`/`isArchived` оригинала
    /// (исход — фасадом `CoreOutcome`, design D9), в режиме создания —
    /// addExercise как пользовательское (`isCustom = true`, `createdAt` —
    /// момент сохранения; исход проверяется реактивно — в каталоге
    /// появилось упражнение с id больше максимума до записи).
    /// Успех → onSaved с id (навигация назад; create — id вставки из диффа
    /// каталога, edit — id оригинала, design D5), провал → isSaveError,
    /// экран открыт.
    func save(onSaved: @escaping (Int64) -> Void) {
        guard uiState.canSave, let draft = draftOf(uiState, originalExercise: originalExercise) else { return }
        // CREATE/EDIT — по наличию оригинала; на вызове операции (design D10)
        let action = originalExercise != nil ? AnalyticsEvent.UserActionType.EDIT : AnalyticsEvent.UserActionType.CREATE
        analyticsProvider.log(event: .UserAction(action: action, value: nil))
        if originalExercise != nil {
            repository.updateExercise(exercise: draft) { [weak self] value, error in
                Task { @MainActor in
                    guard let self else { return }
                    if !CoreOutcome(error: error, outcome: value).isFailure {
                        onSaved(draft.id)
                    } else {
                        self.setSaveError()
                    }
                }
            }
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Максимум id до записи: новая запись всегда получает больший
            // (autoincrement) — критерий реактивной проверки исхода.
            let before = await firstCatalog()
            guard let before else {
                setSaveError()
                return
            }
            let maxId = before.map(\.id).max() ?? 0
            repository.addExercise(exercise: draft) { [weak self] _, error in
                Task { @MainActor in
                    guard let self else { return }
                    if error != nil {
                        self.setSaveError()
                        return
                    }
                    let after = await self.firstCatalog()
                    if let after, let inserted = after.first(where: { $0.id > maxId }) {
                        onSaved(inserted.id)
                    } else {
                        self.setSaveError()
                    }
                }
            }
        }
    }

    // MARK: - Приватно

    /// Свежий снимок реактивного каталога (первая эмиссия нового collect).
    private func firstCatalog() async -> [Exercise]? {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise]
    }

    /// Сборка черновика `Exercise` из полей формы — единая точка
    /// нормализации trim() для diff-а [refreshHasChanges] и [save] (паритет
    /// draftOf): `nil` — имя или категория не заполнены. В режиме
    /// редактирования id/createdAt/isCustom/isArchived берутся из оригинала.
    private func draftOf(
        _ state: ExerciseCreateUiState,
        originalExercise: Exercise?
    ) -> Exercise? {
        let name = state.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name, !name.isEmpty, let category = state.categoryName else { return nil }
        return Exercise(
            id: originalExercise?.id ?? 0,
            name: name,
            category: category,
            isCustom: originalExercise?.isCustom ?? true,
            comment: normalizedComment(state.comment),
            createdAt: originalExercise?.createdAt ?? nowProvider(),
            measuredBy: state.measuredBy,
            isArchived: originalExercise?.isArchived ?? false,
            iconNumber: state.iconNumber.map { KotlinInt(int: Int32($0)) }
        )
    }

    /// Комментарий без внешних пробелов; blank — `nil` (паритет
    /// `state.comment?.trim()?.takeIf { it.isNotEmpty() }`).
    private func normalizedComment(_ comment: String?) -> String? {
        let trimmed = comment?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else { return nil }
        return trimmed
    }

    // MARK: - Edit-режим (edit-delete-exercise, паритет ExerciseCreateViewModel.kt)

    /// Однократный резолв оригинала по `exerciseId` из реактивных списков —
    /// сначала активный каталог, затем архив (suspend `getExercise` из Swift
    /// недоступен: бокс `kotlin.Result` в ObjC-мосте opaque). Не найден при
    /// обоих загруженных списках — `isExerciseMissing` (Decision 5, паритет
    /// getExercise → null/failure Android-VM); успешный резолв — снимок
    /// [originalExercise] и предзаполнение формы.
    private func tryResolveOriginal() {
        guard !hasResolvedOriginal, activeCatalogLoaded, archivedCatalogLoaded else { return }
        guard let match = activeCatalog.first(where: { $0.id == exerciseId })
            ?? archivedCatalog.first(where: { $0.id == exerciseId })
        else {
            hasResolvedOriginal = true
            uiState = rebuild(isExerciseMissing: true)
            return
        }
        hasResolvedOriginal = true
        originalExercise = match
        prefillFields(from: match)
    }

    /// Предзаполнение полей формы загруженным упражнением (паритет
    /// prefillState Android-VM); следом пересчитывается `hasChanges`.
    private func prefillFields(from exercise: Exercise) {
        uiState = rebuild(
            name: exercise.name,
            categoryName: exercise.category,
            measuredBy: exercise.measuredBy,
            comment: .some(exercise.comment ?? ""),
            iconNumber: .some(exercise.iconNumber?.intValue)
        )
        refreshHasChanges()
    }

    /// Пересчёт `hasChanges` сравнением черновика с оригиналом (паритет
    /// updateState Android-VM). В режиме создания оригинала нет —
    /// `hasChanges` остаётся `false`.
    private func refreshHasChanges() {
        guard let original = originalExercise else { return }
        guard let draft = draftOf(uiState, originalExercise: original) else {
            uiState = rebuild(hasChanges: false)
            return
        }
        uiState = rebuild(hasChanges: !Self.exerciseMatchesOriginal(draft, original))
    }

    /// Признак провала сохранения — rebuild целого state (let-модель).
    private func setSaveError() {
        uiState = rebuild(isSaveError: true)
    }

    /// Поля упражнения равны: `id`/`createdAt`/`isCustom`/`isArchived`
    /// черновика взяты из оригинала, значимые сравниваются по значениям.
    private static func exerciseMatchesOriginal(
        _ draft: Exercise,
        _ original: Exercise
    ) -> Bool {
        draft.name == original.name
            && draft.category == original.category
            && draft.measuredBy === original.measuredBy
            && draft.comment == original.comment
            && draft.isCustom == original.isCustom
            && draft.isArchived == original.isArchived
            && draft.createdAt == original.createdAt
            && draft.iconNumber?.intValue == original.iconNumber?.intValue
    }
}
