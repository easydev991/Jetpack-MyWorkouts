import SharedKit

// MARK: - UiState (паритет AppearanceUiState.kt)

/// UI State экрана «Оформление приложения» (паритет
/// `AppearanceUiState.kt`). `useDynamicColors` не переносится (design
/// D4): Material You не применим на iOS, ключ DataStore
/// `use_dynamic_colors` игнорируется, тогл на экране отсутствует.
struct AppearanceUiState {
    /// Текущая выбранная тема приложения; дефолт — системная. let-модель:
    /// мутация — только rebuild целого state (паритет Kotlin val-модели).
    let theme: AppTheme

    init(theme: AppTheme = .system) {
        self.theme = theme
    }
}
