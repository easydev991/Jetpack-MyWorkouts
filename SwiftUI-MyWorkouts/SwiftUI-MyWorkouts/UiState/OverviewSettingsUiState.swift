import SharedKit

// MARK: - UiState (паритет OverviewSettingsUiState.kt)

/// UI State экрана настроек обзора (паритет OverviewSettingsUiState.kt,
/// образец — EntrySettingsUiState).
struct OverviewSettingsUiState {
    /// Видимость вкладок обзора; отсутствие ключа трактуется как
    /// «вкладка отображается» (`true`). Дефолт — все включены.
    /// let-модель: мутация — только rebuild целого state (паритет Kotlin val).
    let visibility: [OverviewTab: Bool]

    /// Есть хотя бы одна выключенная вкладка — показать кнопку «Включить все».
    var hasAnyDisabled: Bool {
        visibility.values.contains(false)
    }

    init(visibility: [OverviewTab: Bool] = OverviewTab.entries.reduce(into: [:]) {
        $0[$1] = true
    }) {
        self.visibility = visibility
    }
}
