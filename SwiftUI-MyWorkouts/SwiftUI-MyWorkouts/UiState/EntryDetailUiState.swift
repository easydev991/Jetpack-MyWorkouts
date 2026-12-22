import SharedKit

// MARK: - UiState (паритет EntryDetailUiState.kt)

/// UI State экрана деталей записи (паритет EntryDetailUiState.kt, design
/// Decision 3): взаимоисключающие визуальные состояния.
enum EntryDetailUiState {
    /// До первой эмиссии репозитория — пустой контент.
    case loading

    /// Запись найдена — детали записи на экране.
    case success(data: EntryListItem)

    /// Запись отсутствует (`nil` от `entryById`) — заглушка «не найдена».
    case error
}
