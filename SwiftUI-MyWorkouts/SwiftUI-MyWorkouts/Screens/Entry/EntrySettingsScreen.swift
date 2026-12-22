import SharedKit
import SwiftUI

/// Экран «Настроить экран» (паритет EntrySettingsScreen.kt): тогглы
/// видимости опциональных полей формы записи, кнопка «Включить все».
/// VM-обёртка над `EntrySettingsViewModel` (паритет Kotlin-VM: чтение
/// `AppSettingsDataStore.entryFieldVisibility`, сохранение переключений);
/// вся верстка — в `EntrySettingsScreenContent` (соседний файл).
struct EntrySettingsScreen: View {
    @State private var viewModel: EntrySettingsViewModel

    init(viewModel: EntrySettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        EntrySettingsScreenContent(
            visibility: viewModel.uiState.visibility,
            onToggleField: { viewModel.setFieldVisible(field: $0, visible: $1) },
            onEnableAll: { viewModel.enableAll() }
        )
    }
}
