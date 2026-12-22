import SharedKit
import SwiftUI

// Экран настроек обзора (паритет OverviewSettingsScreen.kt): подзаголовок,
// тогглы видимости вкладок, кнопка «Включить все», пока выключена хотя бы
// одна вкладка. UI не владеет состоянием — запрет выключения последней
// вкладки обеспечивает VM (тоггл игнорируется, spec).

/// Экран настроек обзора: VM-обёртка над `OverviewSettingsViewModel` —
/// подписка на `uiState`, делегирование тогглов (паритет VM-обёртки
/// EntrySettingsScreen); вся вёрстка — в `OverviewSettingsScreenContent`
/// (соседний файл).
struct OverviewSettingsScreen: View {
    @State private var viewModel: OverviewSettingsViewModel

    init(viewModel: OverviewSettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        OverviewSettingsScreenContent(
            visibility: viewModel.uiState.visibility,
            onTabToggle: { viewModel.setTabVisible(tab: $0, visible: $1) },
            onEnableAll: { viewModel.enableAll() }
        )
    }
}
