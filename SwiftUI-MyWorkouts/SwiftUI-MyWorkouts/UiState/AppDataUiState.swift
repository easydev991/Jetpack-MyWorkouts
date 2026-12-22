// MARK: - UiState (паритет AppDataUiState.kt)

/// UI State экрана «Данные приложения» (паритет `AppDataUiState.kt`):
/// взаимоисключающих визуальных состояний нет — ошибки одноразовые
/// события (`result`), а не состояние экрана.
struct AppDataUiState {
    /// Есть записи, пользовательские упражнения или пользовательские
    /// категории (активные и архивные — архивация не отменяет «данных
    /// пользователя»); стандартный набор данными пользователя не считается.
    let hasData: Bool

    /// Идёт любая операция — все кнопки экрана заблокированы.
    let isBusy: Bool

    /// Одноразовый результат операции; `nil` — нечего показывать,
    /// экран сбрасывает его после показа через `clearResult()`.
    let result: AppDataResult?

    init(hasData: Bool = false, isBusy: Bool = false, result: AppDataResult? = nil) {
        self.hasData = hasData
        self.isBusy = isBusy
        self.result = result
    }
}
