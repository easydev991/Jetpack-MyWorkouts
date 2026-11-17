import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет ExerciseCreateUiState.kt)

/// UI State экрана создания/редактирования упражнения. Текстовые поля хранят
/// сырой ввод пользователя; нормализация trim() — единая точка в save
/// (спека «Сохранение — create/addExercise и edit/updateExercise с popBackStack»).
struct ExerciseCreateUiState {
    /// Название упражнения — сырой ввод (`nil` — не тронуто).
    var name: String?

    /// Имя выбранной категории (`nil` — не выбрана; ссылка по имени —
    /// custom-categories, design Decision 1).
    var categoryName: String?

    /// Активные категории из БД — реактивная подписка VM (custom-categories,
    /// этап 8).
    var availableCategories: [SharedKit.Category] = []

    /// Тип измерения; по умолчанию REPS — большинство упражнений на повторы.
    var measuredBy: ExerciseMeasuredBy = .reps

    /// Комментарий — сырой ввод (`nil` — не тронут).
    var comment: String?

    /// Номер иконки в наборе ресурсов (`nil` — «Без иконки»).
    var iconNumber: Int?

    /// Признак провала последнего сохранения.
    var isSaveError = false

    /// Экран открыт с `exerciseId != -1` (режим редактирования) — в том
    /// числе пока упражнение не загружено или не найдено.
    var isEditMode = false

    /// Есть отличия формы от загруженного упражнения (edit-режим).
    var hasChanges = false

    /// При открытии edit-режима упражнение отсутствует в БД (или не
    /// загрузилось) — подсказка под кнопкой сохранения (Decision 5).
    var isExerciseMissing = false

    /// Список категорий для дропдауна (паритет dropdownCategories): текущая
    /// категория упражнения, отсутствующая среди активных (архивная),
    /// добавляется в конец; активная не дублируется.
    var dropdownCategories: [SharedKit.Category] {
        guard let current = categoryName,
              !availableCategories.contains(where: { $0.name == current })
        else { return availableCategories }
        return availableCategories
            + [SharedKit.Category(id: 0, name: current, colorArgb: 0, isCustom: false, isArchived: false)]
    }

    /// Вычисляемая доступность сохранения (паритет canSave): название
    /// непустое (после trim), категория выбрана; в edit-режиме — изменения
    /// относительно оригинала; isExerciseMissing — защитный guard.
    var canSave: Bool {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        return !(trimmed?.isEmpty ?? true)
            && categoryName != nil
            && (!isEditMode || hasChanges)
            && !isExerciseMissing
    }

    /// Вычисляемое «есть несохранённые изменения» (паритет hasUnsavedChanges):
    /// в режиме создания — заполнено любое текстовое поле или выбрана
    /// категория или выбрана иконка; measuredBy в формулу не входит; в
    /// режиме редактирования — hasChanges.
    var hasUnsavedChanges: Bool {
        if isEditMode {
            return hasChanges
        }
        let nameFilled = !(name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let commentFilled = !(comment?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return nameFilled || categoryName != nil || commentFilled || iconNumber != nil
    }
}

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
        var initial = ExerciseCreateUiState()
        initial.isEditMode = exerciseId != ExerciseCreateViewModel.noExerciseId
        uiState = initial

        // Реактивная подписка на активные категории (custom-categories,
        // этап 8): категории, созданные в другой сессии, появляются в
        // дропдауне без пересоздания экрана.
        categoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            uiState.availableCategories = (value as? NSArray) as? [SharedKit.Category] ?? []
        }
        repository.categories().collect(collector: categoriesCollector) { _ in }

        // Edit-режим: реактивный резолв оригинала из каталога и архива по id
        // маршрута (suspend `getExercise` из Swift недоступен — бокс
        // `kotlin.Result` opaque). Не найден при обоих загруженных списках —
        // подсказка «упражнение недоступно» + disabled Save (Decision 5).
        if exerciseId != Self.noExerciseId {
            activeCatalogCollector.onValue = { [weak self] value in
                guard let self else { return }
                activeCatalog = (value as? NSArray) as? [Exercise] ?? []
                activeCatalogLoaded = true
                tryResolveOriginal()
            }
            repository.exercises(query: "").collect(collector: activeCatalogCollector) { _ in }
            archivedCatalogCollector.onValue = { [weak self] value in
                guard let self else { return }
                archivedCatalog = (value as? NSArray) as? [Exercise] ?? []
                archivedCatalogLoaded = true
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

    /// Ввод названия; сбрасывает ошибку сохранения.
    func onNameChange(text: String) {
        uiState.name = text
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Выбор категории по имени; сбрасывает ошибку сохранения.
    func onCategoryChange(category: String) {
        uiState.categoryName = category
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Выбор типа измерения; сбрасывает ошибку сохранения.
    func onMeasuredByChange(measuredBy: ExerciseMeasuredBy) {
        uiState.measuredBy = measuredBy
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Ввод комментария; сбрасывает ошибку сохранения.
    func onCommentChange(text: String) {
        uiState.comment = text
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Выбор иконки (`nil` — «Без иконки»); сбрасывает ошибку сохранения.
    func onIconNumberChange(iconNumber: Int?) {
        uiState.iconNumber = iconNumber
        uiState.isSaveError = false
        refreshHasChanges()
    }

    // MARK: - Сохранение

    /// Сохраняет форму сборщиком draftOf: в режиме редактирования —
    /// updateExercise с `id`/`createdAt`/`isCustom`/`isArchived` оригинала
    /// (исход — по каналу завершения, паритет дискриминации AppDataViewModel),
    /// в режиме создания — addExercise как пользовательское (`isCustom =
    /// true`, `createdAt` — момент сохранения; исход проверяется реактивно —
    /// в каталоге появилось упражнение с id больше максимума до записи).
    /// Успех → onSaved (навигация назад), провал → isSaveError, экран открыт.
    func save(onSaved: @escaping () -> Void) {
        guard uiState.canSave, let draft = draftOf(uiState, originalExercise: originalExercise) else { return }
        // CREATE/EDIT — по наличию оригинала; на вызове операции (design D10)
        let action = originalExercise != nil ? UserActionType.EDIT : UserActionType.CREATE
        analyticsProvider.log(event: .UserAction(action: action, value: nil))
        if originalExercise != nil {
            repository.updateExercise(exercise: draft) { [weak self] outcome, error in
                Task { @MainActor in
                    guard let self else { return }
                    if error == nil, !Self.isFailureBox(outcome) {
                        onSaved()
                    } else {
                        self.uiState.isSaveError = true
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
                uiState.isSaveError = true
                return
            }
            let maxId = before.map(\.id).max() ?? 0
            repository.addExercise(exercise: draft) { [weak self] _, error in
                Task { @MainActor in
                    guard let self else { return }
                    if error != nil {
                        self.uiState.isSaveError = true
                        return
                    }
                    let after = await self.firstCatalog()
                    if let after, after.contains(where: { $0.id > maxId }) {
                        onSaved()
                    } else {
                        self.uiState.isSaveError = true
                    }
                }
            }
        }
    }

    // MARK: - Приватно

    /// Свежий снимок реактивного каталога (первая эмиссия нового collect).
    private func firstCatalog() async -> [Exercise]? {
        let value = await firstFlowValue(of: repository.exercises(query: ""))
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
            uiState.isExerciseMissing = true
            return
        }
        hasResolvedOriginal = true
        originalExercise = match
        prefillFields(from: match)
    }

    /// Предзаполнение полей формы загруженным упражнением (паритет
    /// prefillState Android-VM); следом пересчитывается `hasChanges`.
    private func prefillFields(from exercise: Exercise) {
        uiState.name = exercise.name
        uiState.categoryName = exercise.category
        uiState.measuredBy = exercise.measuredBy
        uiState.comment = exercise.comment ?? ""
        uiState.iconNumber = exercise.iconNumber?.intValue
        refreshHasChanges()
    }

    /// Пересчёт `hasChanges` сравнением черновика с оригиналом (паритет
    /// updateState Android-VM). В режиме создания оригинала нет —
    /// `hasChanges` остаётся `false`.
    private func refreshHasChanges() {
        guard let original = originalExercise else { return }
        guard let draft = draftOf(uiState, originalExercise: original) else {
            uiState.hasChanges = false
            return
        }
        uiState.hasChanges = !Self.exerciseMatchesOriginal(draft, original)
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

    /// Признак failure в Result-боксе канала завершения (паритет isFailure
    /// AppDataViewModel.swift:508): failure приходит либо NSError'ом (бросок
    /// через мост), либо неразвёрнутым боксом «Failure(...)».
    private static func isFailureBox(_ outcome: Any?) -> Bool {
        guard let outcome else { return false }
        return String(describing: outcome).hasPrefix("Failure(")
    }
}
