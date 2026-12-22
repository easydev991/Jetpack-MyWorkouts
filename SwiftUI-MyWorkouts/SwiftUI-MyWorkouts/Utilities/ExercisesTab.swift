import Foundation

// MARK: - Вкладка экрана «Упражнения» (паритет ExercisesUiState.kt)

/// Вкладка экрана «Упражнения» (custom-categories, design Decision 6):
/// хранится в VM, НЕ персистится между запусками приложения. Raw-значения —
/// имена Kotlin-констант (значение события аналитики — имя в lowercase).
enum ExercisesTab: String {
    /// Список упражнений (каталог).
    case exercises = "EXERCISES"

    /// Список активных категорий.
    case categories = "CATEGORIES"
}
