import SharedKit
import SwiftUI

// MARK: - Экран деталей упражнения (VM-обёртка, паритет ExerciseDetailScreen.kt)

/// Экран деталей упражнения: только просмотр, VM-обёртка над
/// `ExerciseDetailViewModel` (контракт VM — пакет 1, tasks.md 3.1–3.2:
/// uiState Loading/Success/Error, трёхшаговое удаление с пре-чеком,
/// one-shot снекбар ошибок). Вся верстка — в `ExerciseDetailScreenContent`.
struct ExerciseDetailScreen: View {
    @State private var viewModel: ExerciseDetailViewModel
    let onBackClick: () -> Void
    let onEditClick: () -> Void

    /// Текст one-shot снекбара; `nil` — скрыт (паритет SnackbarHostState).
    @State private var snackbarText: String?

    /// Длительность показа снекбара (паритет ExercisesScreen: ≈3 с).
    private static let snackbarDurationMs: UInt64 = 3000

    init(
        viewModel: ExerciseDetailViewModel,
        onBackClick: @escaping () -> Void,
        onEditClick: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onEditClick = onEditClick
    }

    var body: some View {
        ExerciseDetailScreenContent(
            uiState: viewModel.uiState,
            pendingDelete: viewModel.pendingDelete,
            onDeleteClick: { viewModel.requestDelete() },
            onDeleteConfirm: { viewModel.confirmDelete(onDeleted: onBackClick) },
            onDeleteDismiss: { viewModel.cancelDelete() },
            onEditClick: onEditClick
        )
        // Снекбар one-shot: приход ошибки (смена Equatable-проекции) —
        // показ текста и немедленный сброс канала VM (паритет
        // ExercisesScreen.onErrorShown после showSnackbar).
        .onChange(of: errorTrigger) { _, new in
                guard let message = snackbarMessage(for: new) else { return }
                snackbarText = message
                viewModel.onErrorShown()
            }
            .task(id: snackbarText) {
                guard snackbarText != nil else { return }
                try? await Task.sleep(nanoseconds: Self.snackbarDurationMs * 1_000_000)
                if !Task.isCancelled {
                    snackbarText = nil
                }
            }
            .overlay(alignment: .bottom) { snackbarView }
    }

    // MARK: Снекбар ошибок удаления (паритет ExercisesErrorSnackbar)

    /// Equatable-проекция one-shot ошибки UiState: SharedKit-классы ошибок
    /// не Equatable, поэтому для `.onChange` ошибка сворачивается в enum-вид.
    private struct ErrorTrigger: Equatable {
        var delete: DeleteErrorKind?
    }

    private var errorTrigger: ErrorTrigger {
        ErrorTrigger(delete: DeleteErrorMessages.kind(for: viewModel.deleteError))
    }

    /// Локализованный текст ошибки для снекбара (паритет deleteErrorText).
    private func snackbarMessage(for trigger: ErrorTrigger) -> String? {
        trigger.delete.map(DeleteErrorMessages.message(for:))
    }
}

// MARK: - Фрагменты верстки

private extension ExerciseDetailScreen {
    /// Плашка снекбара: инверсная подложка (паритет тёмного Snackbar M3).
    @ViewBuilder
    var snackbarView: some View {
        if let snackbarText {
            Text(snackbarText)
                .font(.subheadline)
                .foregroundStyle(Color(.systemBackground))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.9), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
        }
    }
}
