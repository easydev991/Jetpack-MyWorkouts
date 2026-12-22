import SharedKit
import SwiftUI

// MARK: - Экран создания упражнения (VM-обёртка, паритет ExerciseCreateScreen.kt)

/// Экран создания упражнения (`exerciseId == -1`) и редактирования
/// (`exerciseId != -1`, edit-delete-exercise): VM-обёртка над
/// `ExerciseCreateViewModel` (контракт VM — пакет 1, tasks.md 5.1) —
/// подписка на состояние и колбэки; вся верстка — в
/// `ExerciseCreateScreenContent` (соседний файл).
struct ExerciseCreateScreen: View {
    @State private var viewModel: ExerciseCreateViewModel
    let onBackClick: () -> Void
    /// Успешное сохранение — id упражнения (create — id вставки, edit —
    /// id оригинала; design D5): навигация после создания из пикера
    /// возвращает выбор сразу на форму записи (design D4).
    let onSaved: (Int64) -> Void

    init(
        viewModel: ExerciseCreateViewModel,
        onBackClick: @escaping () -> Void,
        onSaved: @escaping (Int64) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onSaved = onSaved
    }

    var body: some View {
        ExerciseCreateScreenContent(
            uiState: viewModel.uiState,
            onNameChange: { viewModel.onNameChange(text: $0) },
            onCategoryChange: { viewModel.onCategoryChange(category: $0) },
            onMeasuredByChange: { viewModel.onMeasuredByChange(measuredBy: $0) },
            onCommentChange: { viewModel.onCommentChange(text: $0) },
            onIconNumberChange: { viewModel.onIconNumberChange(iconNumber: $0) },
            onSaveClick: { viewModel.save(onSaved: onSaved) },
            onBackClick: onBackClick
        )
    }
}
