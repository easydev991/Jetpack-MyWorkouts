// MARK: - UiState (паритет ArchivedExercisesUiState.kt)

/// UI State экрана «Архив» — паритет ArchivedExercisesUiState.kt:
/// Loading/Success БЕЗ Error-ветки — единственный источник — офлайн
/// Room-Flow. Пустое состояние вычисляется из списков на use site.
enum ArchivedExercisesUiState {
    /// Начальное состояние до первых эмиссий репозитория.
    case loading

    /// Загруженное состояние: архив упражнений + архив категорий + выбранная
    /// вкладка (списки отсортированы на стороне SQL).
    case success(ArchivedExercisesSuccessState)
}
