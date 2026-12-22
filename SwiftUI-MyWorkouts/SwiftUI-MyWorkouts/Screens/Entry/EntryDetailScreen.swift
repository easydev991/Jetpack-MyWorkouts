import SharedKit
import SwiftUI

/// Экран деталей записи (паритет EntryDetailScreen.kt): только просмотр,
/// без редактирования на самом экране. VM-обёртка над `EntryDetailViewModel`
/// (паритет Kotlin-VM: uiState Loading/Success/Error, pendingDelete,
/// трёхшаговое удаление с навигацией назад после успеха); вся верстка —
/// в `EntryDetailScreenContent`.
struct EntryDetailScreen: View {
    @State private var viewModel: EntryDetailViewModel
    let onBackClick: () -> Void
    let onEditClick: () -> Void

    init(
        viewModel: EntryDetailViewModel,
        onBackClick: @escaping () -> Void,
        onEditClick: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onEditClick = onEditClick
    }

    var body: some View {
        EntryDetailScreenContent(
            uiState: viewModel.uiState,
            pendingDelete: viewModel.pendingDelete,
            onDeleteClick: { viewModel.requestDelete() },
            onDeleteConfirm: { viewModel.confirmDelete(onDeleted: onBackClick) },
            onDeleteDismiss: { viewModel.cancelDelete() },
            onEditClick: onEditClick,
            onBackClick: onBackClick
        )
    }
}
