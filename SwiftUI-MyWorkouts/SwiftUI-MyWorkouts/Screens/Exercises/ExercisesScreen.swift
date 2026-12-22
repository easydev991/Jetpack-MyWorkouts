import SharedKit
import SwiftUI

// MARK: - Экран «Упражнения» (VM-обёртка, паритет ExercisesScreen.kt)

/// Экран «Упражнения» — вкладка каталога: VM-обёртка над `ExercisesViewModel`
/// (контракт VM — пакет 1, tasks.md 5.1) — подписка на `uiState`,
/// one-shot снекбар ошибок (паритет `ExercisesErrorSnackbar`: типизированные
/// причины удаления/архивации упражнений и категорий, упражнения
/// приоритетнее категорий). Вся верстка — в `ExercisesScreenContent`
/// (соседний файл).
struct ExercisesScreen: View {
    @State private var viewModel: ExercisesViewModel
    let onAddExerciseClick: () -> Void
    let onAddCategoryClick: () -> Void
    let onArchivedExercisesClick: () -> Void
    var onEditExercise: (Int64) -> Void = { _ in }
    var onEditCategory: (Int64) -> Void = { _ in }
    /// Тап строки каталога — открытие деталей упражнения (tasks.md 3.4).
    var onOpenExercise: (Int64) -> Void = { _ in }

    /// Текст one-shot снекбара; `nil` — скрыт (паритет SnackbarHostState).
    @State private var snackbarText: String?

    /// Провайдер аналитики из environment (tap-события экрана, design D10):
    /// инъекция — `.environment(\.analyticsService)` в корне окна,
    /// Noop-дефолт накрывает превью и isolated-рендеры без инъекции.
    @Environment(\.analyticsService) private var analytics

    /// Длительность показа снекбара (паритет duration SnackbarDefaults.Short
    /// ≈ 3 с у Android-аналога).
    private static let snackbarDurationMs: UInt64 = 3000

    init(
        viewModel: ExercisesViewModel,
        onAddExerciseClick: @escaping () -> Void,
        onAddCategoryClick: @escaping () -> Void,
        onArchivedExercisesClick: @escaping () -> Void,
        onEditExercise: @escaping (Int64) -> Void = { _ in },
        onEditCategory: @escaping (Int64) -> Void = { _ in },
        onOpenExercise: @escaping (Int64) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onAddExerciseClick = onAddExerciseClick
        self.onAddCategoryClick = onAddCategoryClick
        self.onArchivedExercisesClick = onArchivedExercisesClick
        self.onEditExercise = onEditExercise
        self.onEditCategory = onEditCategory
        self.onOpenExercise = onOpenExercise
    }

    var body: some View {
        ExercisesScreenContent(
            uiState: viewModel.uiState,
            onAddExerciseClick: {
                // FAB-событие в точке нажатия (паритет design D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_EXERCISE_CREATE, value: nil)
                )
                onAddExerciseClick()
            },
            onAddCategoryClick: {
                analytics.log(
                    event: .UserAction(action: .OPEN_CATEGORY_CREATE, value: nil)
                )
                onAddCategoryClick()
            },
            onTabSelect: { viewModel.selectTab(tab: $0) },
            onArchivedExercisesClick: onArchivedExercisesClick,
            onRequestEdit: { exercise in
                onEditExercise(exercise.id)
            },
            onOpenExercise: { id in
                // Единый канал открытия деталей: лог события + навигация
                // (паритет MainScreen.onOpenDetails, design D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_EXERCISE_DETAIL, value: nil)
                )
                onOpenExercise(id)
            },
            onRequestArchive: { viewModel.requestArchive(item: $0) },
            onRequestDelete: { viewModel.requestDelete(item: $0) },
            onConfirmDelete: { viewModel.confirmDelete() },
            onCancelDelete: { viewModel.cancelDelete() },
            onConfirmArchive: { viewModel.confirmArchive(suppress: $0) },
            onCancelArchive: { viewModel.cancelArchive() },
            onRequestCategoryEdit: { onEditCategory($0.id) },
            onRequestCategoryArchive: { viewModel.requestCategoryArchive(id: $0.id) },
            onRequestCategoryDelete: { viewModel.requestCategoryDelete(category: $0) },
            onConfirmCategoryDelete: { viewModel.confirmCategoryDelete() },
            onCancelCategoryDelete: { viewModel.cancelCategoryDelete() },
            onConfirmCategoryArchive: { viewModel.confirmCategoryArchive(suppress: $0) },
            onCancelCategoryArchive: { viewModel.cancelCategoryArchive() }
        )
        // Снекбар one-shot: приход ошибки (смена Equatable-проекции) —
        // показ текста, немедленный сброс канала VM (паритет onErrorShown
        // после showSnackbar), локальный текст живёт 3 с независимо.
        .onChange(of: errorTrigger) { _, new in
                guard let message = snackbarMessage(for: new) else { return }
                snackbarText = message
                if new.exerciseDelete != nil || new.exerciseArchive {
                    viewModel.onErrorShown()
                } else {
                    viewModel.onCategoryErrorShown()
                }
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

    // MARK: Снекбар ошибок (паритет ExercisesErrorSnackbar)

    /// Equatable-проекция one-shot ошибок UiState: SharedKit-классы ошибок
    /// не Equatable, поэтому для `.onChange` ошибки сворачиваются в enum-
    /// виды. `nil`/false — канала нет.
    private struct ErrorTrigger: Equatable {
        var exerciseDelete: DeleteErrorKind?
        var exerciseArchive = false
        var categoryDelete: CategoryDeleteErrorKind?
        var categoryArchive = false
    }

    /// Вид ошибки удаления категории (паритет DeleteCategoryError).
    private enum CategoryDeleteErrorKind: Equatable {
        case usedByExercises
        case standardCategory
        case lastActive
        case other
    }

    private var errorTrigger: ErrorTrigger {
        guard case let .success(success) = viewModel.uiState else { return ErrorTrigger() }
        return ErrorTrigger(
            exerciseDelete: exerciseDeleteKind(success.deleteError),
            exerciseArchive: success.archiveError,
            categoryDelete: categoryDeleteKind(success.categoryDeleteError),
            categoryArchive: success.categoryArchiveError
        )
    }

    private func exerciseDeleteKind(_ error: DeleteExerciseError?) -> DeleteErrorKind? {
        DeleteErrorMessages.kind(for: error)
    }

    private func categoryDeleteKind(_ error: DeleteCategoryError?) -> CategoryDeleteErrorKind? {
        if error is DeleteCategoryError.UsedByExercises {
            return .usedByExercises
        }
        if error is DeleteCategoryError.StandardCategory {
            return .standardCategory
        }
        if error is DeleteCategoryError.LastActive {
            return .lastActive
        }
        if error is DeleteCategoryError.Other {
            return .other
        }
        return nil
    }

    /// Локализованный текст ошибки для снекбара (паритет
    /// deleteErrorText/categoryDeleteErrorText + флаги архивации):
    /// упражнения приоритетнее категорий.
    private func snackbarMessage(for trigger: ErrorTrigger) -> String? {
        if let kind = trigger.exerciseDelete {
            return DeleteErrorMessages.message(for: kind)
        }
        if trigger.exerciseArchive {
            return String(localized: .exerciseLastActiveArchiveError)
        }
        if let kind = trigger.categoryDelete {
            switch kind {
            case .usedByExercises:
                return String(localized: .categoryDeleteErrorUsedByExercises)
            case .standardCategory:
                return String(localized: .categoryDeleteErrorStandard)
            case .lastActive:
                return String(localized: .categoryLastActiveDeleteError)
            case .other:
                return String(localized: .categoryDeleteErrorGeneric)
            }
        }
        if trigger.categoryArchive {
            return String(localized: .categoryLastActiveArchiveError)
        }
        return nil
    }
}

// MARK: - Фрагменты верстки

private extension ExercisesScreen {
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
