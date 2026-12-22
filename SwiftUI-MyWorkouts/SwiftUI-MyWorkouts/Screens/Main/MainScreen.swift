import SharedKit
import SwiftUI

// MARK: - Главный экран

// Субкомпоненты — соседние файлы (MainScreenContent, EntryRowView,
// SectionHeaderView); группировка записей и форматтеры секций —
// Utilities/ (DateSection, DateFormatter+SectionDate).

/// Главный экран — вкладка «Тренировки» (паритет MainScreen.kt): VM-обёртка
/// над `MainViewModel` (пакет 1, контракт секции 4) — подписка на
/// `uiState`, делегирование удаления. Review-запрос живёт не здесь, а в
/// ветке успеха сохранения записи (EntryCreateViewModel.save →
/// ReviewAutoRequestCoordinator): показ экрана его не инициирует. Вся
/// верстка — в `MainScreenContent`.
struct MainScreen: View {
    @State private var viewModel: MainViewModel
    let onAddEntryClick: () -> Void
    let onEditEntryClick: (Int64) -> Void
    let onOverviewClick: () -> Void
    let onOpenEntryClick: (Int64) -> Void

    /// Провайдер аналитики из environment (tap-события экрана, design D10):
    /// инъекция — `.environment(\.analyticsService)` в корне окна,
    /// Noop-дефолт накрывает превью и isolated-рендеры без инъекции.
    @Environment(\.analyticsService) private var analytics

    init(
        viewModel: MainViewModel,
        onAddEntryClick: @escaping () -> Void,
        onEditEntryClick: @escaping (Int64) -> Void = { _ in },
        onOverviewClick: @escaping () -> Void = {},
        onOpenEntryClick: @escaping (Int64) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onAddEntryClick = onAddEntryClick
        self.onEditEntryClick = onEditEntryClick
        self.onOverviewClick = onOverviewClick
        self.onOpenEntryClick = onOpenEntryClick
    }

    var body: some View {
        MainScreenContent(
            uiState: viewModel.uiState,
            onAddEntryClick: {
                // FAB-событие в точке нажатия (паритет design D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_ENTRY_CREATE, value: nil)
                )
                onAddEntryClick()
            },
            onOverviewClick: {
                analytics.log(
                    event: .UserAction(action: .OPEN_OVERVIEW, value: nil)
                )
                onOverviewClick()
            },
            onEditEntryClick: onEditEntryClick,
            onRequestDelete: { viewModel.requestDelete(item: $0) },
            onConfirmDelete: { viewModel.confirmDelete() },
            onCancelDelete: { viewModel.cancelDelete() },
            onOpenDetails: { id in
                // Единый канал открытия деталей: лог события + навигация
                // (паритет MainScreen.openEntryDetails, design D9/D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_ENTRY_DETAIL, value: nil)
                )
                onOpenEntryClick(id)
            }
        )
    }
}
