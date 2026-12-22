import SharedKit

/// Поля Success экрана «Архив» (зеркало ArchivedExercisesUiState.Success.kt).
struct ArchivedExercisesSuccessState {
    /// Список архивных упражнений (может быть пустым).
    let exercises: [Exercise]

    /// Список архивных категорий (может быть пустым).
    let categories: [SharedKit.Category]

    /// Выбранная вкладка (переживает пересоздание view, не персистится).
    let selectedTab: ArchivedTab

    init(
        exercises: [Exercise] = [],
        categories: [SharedKit.Category] = [],
        selectedTab: ArchivedTab = .exercises
    ) {
        self.exercises = exercises
        self.categories = categories
        self.selectedTab = selectedTab
    }
}
