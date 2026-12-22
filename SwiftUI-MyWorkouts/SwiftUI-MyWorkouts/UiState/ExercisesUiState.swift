// MARK: - UiState (паритет ExercisesUiState.kt)

/// UI State экрана «Упражнения» (вкладка каталога + вкладка категорий) —
/// паритет ExercisesUiState.kt: иерархия Loading/Success без отдельного
/// Error — единственный источник — офлайн Room-Flow. Пустое состояние
/// вычисляется из списков на use site, без отдельного case.
enum ExercisesUiState {
    /// Начальное состояние до первых эмиссий репозитория.
    case loading

    /// Загруженное состояние: каталог + категории + вкладка + pending-
    /// состояния подтверждений + one-shot ошибки + признак непустого архива.
    case success(ExercisesSuccessState)
}
