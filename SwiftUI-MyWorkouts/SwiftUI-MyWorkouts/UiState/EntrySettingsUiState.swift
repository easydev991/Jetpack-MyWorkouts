import SharedKit

// MARK: - UiState (паритет EntrySettingsUiState.kt)

/// UI State экрана «Настроить экран» (паритет EntrySettingsUiState.kt).
struct EntrySettingsUiState {
    /// Видимость опциональных полей формы записи; отсутствие ключа
    /// трактуется как «поле отображается» (`true`). Дефолт — все включены.
    /// let-модель: мутация — только rebuild целого state (паритет Kotlin val).
    let visibility: [EntryField: Bool]

    init(visibility: [EntryField: Bool] = EntryField.entries.reduce(into: [:]) {
        $0[$1] = true
    }) {
        self.visibility = visibility
    }
}
