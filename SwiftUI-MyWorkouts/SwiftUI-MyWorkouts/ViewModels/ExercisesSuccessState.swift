import SharedKit

/// Поля Success экрана «Упражнения» (зеркало ExercisesUiState.Success.kt).
struct ExercisesSuccessState {
    /// Список упражнений каталога (может быть пустым).
    let exercises: [Exercise]

    /// Активные категории — стандартные и кастомные, сортировка на стороне
    /// SQL (custom-categories, spec «Вкладка „Категории“ — список»).
    let categories: [SharedKit.Category]

    /// Выбранная вкладка (переживает пересоздание view, не персистится).
    let selectedTab: ExercisesTab

    /// Идентификатор упражнения с открытым алертом подтверждения удаления
    /// (`nil` — алерт закрыт; паритет pendingDeleteId, design Decision 3).
    let pendingDeleteId: Int64?

    /// Причина ошибки удаления упражнения для одноразового снекбара;
    /// `nil` — нет ошибки. Сбрасывается через onErrorShown() после показа.
    let deleteError: DeleteExerciseError?

    /// Флаг ошибки архивации упражнения для одноразового снекбара (guard
    /// последнего активного, prevent-from-archiving-all); `false` — нет
    /// ошибки. Сбрасывается через onErrorShown() вместе с deleteError.
    let archiveError: Bool

    /// Идентификатор упражнения с открытым алертом подтверждения архивации
    /// (`nil` — закрыт; паттерн pendingDeleteId, design Decision 7).
    let pendingArchiveId: Int64?

    /// Идентификатор категории с открытым алертом подтверждения удаления
    /// (`nil` — закрыт).
    let pendingCategoryDeleteId: Int64?

    /// Причина ошибки удаления категории для одноразового снекбара.
    let categoryDeleteError: DeleteCategoryError?

    /// Флаг ошибки архивации категории для одноразового снекбара.
    let categoryArchiveError: Bool

    /// Идентификатор категории с открытым алертом подтверждения архивации.
    let pendingCategoryArchiveId: Int64?

    /// Реактивный признак «в архиве есть упражнения или категории» —
    /// условная видимость кнопки архива (exercises-archive design Decision 2).
    let hasArchived: Bool

    init(
        exercises: [Exercise] = [],
        categories: [SharedKit.Category] = [],
        selectedTab: ExercisesTab = .exercises,
        pendingDeleteId: Int64? = nil,
        deleteError: DeleteExerciseError? = nil,
        archiveError: Bool = false,
        pendingArchiveId: Int64? = nil,
        pendingCategoryDeleteId: Int64? = nil,
        categoryDeleteError: DeleteCategoryError? = nil,
        categoryArchiveError: Bool = false,
        pendingCategoryArchiveId: Int64? = nil,
        hasArchived: Bool = false
    ) {
        self.exercises = exercises
        self.categories = categories
        self.selectedTab = selectedTab
        self.pendingDeleteId = pendingDeleteId
        self.deleteError = deleteError
        self.archiveError = archiveError
        self.pendingArchiveId = pendingArchiveId
        self.pendingCategoryDeleteId = pendingCategoryDeleteId
        self.categoryDeleteError = categoryDeleteError
        self.categoryArchiveError = categoryArchiveError
        self.pendingCategoryArchiveId = pendingCategoryArchiveId
        self.hasArchived = hasArchived
    }
}
