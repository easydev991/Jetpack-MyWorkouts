import SharedKit

// MARK: - UiState (паритет MainUiState.kt)

/// UI State главного экрана. Sealed-иерархия `Loading`/`Success` без
/// `Error` — единственный источник — офлайн Room-Flow. Пустое состояние
/// вычисляется из `entries.isEmpty()` на use site.
enum MainUiState {
    /// Начальное состояние до первой эмиссии репозитория.
    case loading

    /// Загруженное состояние: записи (по дате убыванием — сортировка на
    /// стороне SQL) и id записи с открытым алертом удаления (`nil` — закрыт).
    case success(entries: [EntryListItem], pendingDeleteId: Int64?)
}
