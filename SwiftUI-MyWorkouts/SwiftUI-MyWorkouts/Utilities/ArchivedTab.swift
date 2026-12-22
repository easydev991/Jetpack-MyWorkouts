import Foundation

// MARK: - Вкладка экрана «Архив» (паритет ArchivedExercisesUiState.kt)

/// Вкладка экрана «Архив» (custom-categories): хранится в VM, НЕ
/// персистится между запусками приложения. Raw-значения — имена
/// Kotlin-констант (значение события аналитики — имя в lowercase).
enum ArchivedTab: String {
    /// Список архивных упражнений.
    case exercises = "EXERCISES"

    /// Список архивных категорий.
    case categories = "CATEGORIES"
}
