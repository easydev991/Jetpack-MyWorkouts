import SharedKit

// MARK: - UiState (паритет ExerciseCreateUiState.kt)

/// UI State экрана создания/редактирования упражнения. Текстовые поля хранят
/// сырой ввод пользователя; нормализация trim() — единая точка в save
/// (спека «Сохранение — create/addExercise и edit/updateExercise с
/// popBackStack»). let-модель: мутация — только rebuild целого state
/// (паритет Kotlin val-модели с copy()).
struct ExerciseCreateUiState {
    /// Название упражнения — сырой ввод (`nil` — не тронуто).
    let name: String?

    /// Имя выбранной категории (`nil` — не выбрана; ссылка по имени —
    /// custom-categories, design Decision 1).
    let categoryName: String?

    /// Активные категории из БД — реактивная подписка VM (custom-categories,
    /// этап 8).
    let availableCategories: [SharedKit.Category]

    /// Тип измерения; по умолчанию REPS — большинство упражнений на повторы.
    let measuredBy: ExerciseMeasuredBy

    /// Комментарий — сырой ввод (`nil` — не тронут).
    let comment: String?

    /// Номер иконки в наборе ресурсов (`nil` — «Без иконки»).
    let iconNumber: Int?

    /// Признак провала последнего сохранения.
    let isSaveError: Bool

    /// Экран открыт с `exerciseId != -1` (режим редактирования) — в том
    /// числе пока упражнение не загружено или не найдено.
    let isEditMode: Bool

    /// Есть отличия формы от загруженного упражнения (edit-режим).
    let hasChanges: Bool

    /// При открытии edit-режима упражнение отсутствует в БД (или не
    /// загрузилось) — подсказка под кнопкой сохранения (Decision 5).
    let isExerciseMissing: Bool

    init(
        name: String? = nil,
        categoryName: String? = nil,
        availableCategories: [SharedKit.Category] = [],
        measuredBy: ExerciseMeasuredBy = .reps,
        comment: String? = nil,
        iconNumber: Int? = nil,
        isSaveError: Bool = false,
        isEditMode: Bool = false,
        hasChanges: Bool = false,
        isExerciseMissing: Bool = false
    ) {
        self.name = name
        self.categoryName = categoryName
        self.availableCategories = availableCategories
        self.measuredBy = measuredBy
        self.comment = comment
        self.iconNumber = iconNumber
        self.isSaveError = isSaveError
        self.isEditMode = isEditMode
        self.hasChanges = hasChanges
        self.isExerciseMissing = isExerciseMissing
    }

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
