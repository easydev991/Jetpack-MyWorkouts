import SharedKit
import SwiftUI

// MARK: - Экран создания категории (VM-обёртка, паритет CategoryCreateScreen.kt)

/// Экран создания категории (`categoryId == -1`) и переименования
/// (`categoryId != -1`, custom-categories): VM-обёртка над
/// `CategoryCreateViewModel` (контракт VM — пакет 1, tasks.md 5.1) —
/// подписка на состояние и колбэки; вся верстка — в
/// `CategoryCreateScreenContent` (соседний файл; уменьшенная копия
/// `ExerciseCreateScreenContent`).
struct CategoryCreateScreen: View {
    @State private var viewModel: CategoryCreateViewModel
    let onBackClick: () -> Void

    init(viewModel: CategoryCreateViewModel, onBackClick: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
    }

    var body: some View {
        CategoryCreateScreenContent(
            uiState: viewModel.uiState,
            onNameChange: { viewModel.onNameChange(text: $0) },
            onRegenerateColorClick: { viewModel.onRegenerateColorClick() },
            onSaveClick: { viewModel.save(onSaved: onBackClick) },
            onBackClick: onBackClick
        )
    }
}
