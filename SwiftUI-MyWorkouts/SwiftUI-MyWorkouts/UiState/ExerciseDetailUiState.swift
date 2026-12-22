import SharedKit

// MARK: - UiState (паритет ExerciseDetailUiState.kt)

/// UI State экрана деталей упражнения (exercise-detail-screen, design D4):
/// взаимоисключающие визуальные состояния.
enum ExerciseDetailUiState {
    /// До первой эмиссии репозитория — пустой контент.
    case loading

    /// Упражнение найдено в каталоге — детали на экране.
    case success(data: Exercise)

    /// Упражнение исчезло из каталога (удалено/заархивировано извне) —
    /// заглушка «не найдена».
    case error
}
