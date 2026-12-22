import SharedKit
import SwiftUI

/// Экран записи о выполнении (паритет EntryCreateScreen.kt): создание
/// (FAB, `entryId == -1`) и редактирование (`entryId != -1`) — VM-обёртка
/// над `EntryCreateViewModel` (пакет 1, контракт секции 4); вся верстка —
/// в `EntryCreateScreenContent` (соседний файл).
struct EntryCreateScreen: View {
    @State private var viewModel: EntryCreateViewModel
    let onBackClick: () -> Void
    let onOpenSettings: () -> Void
    /// Открытие экрана выбора упражнения (exercise-picker-screen); в
    /// роут-контейнерах подключается координатором (design D4).
    let onOpenExercisePicker: () -> Void

    init(
        viewModel: EntryCreateViewModel,
        onBackClick: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onOpenExercisePicker: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onOpenSettings = onOpenSettings
        self.onOpenExercisePicker = onOpenExercisePicker
    }

    var body: some View {
        EntryCreateScreenContent(
            uiState: viewModel.uiState,
            onExerciseChange: { viewModel.onExerciseChange(exercise: $0) },
            onSetsChange: { viewModel.onSetsChange(text: $0) },
            onRepsChange: { viewModel.onRepsChange(text: $0) },
            onDurationChange: { viewModel.onDurationChange(durationSec: $0) },
            onWeightChange: { viewModel.onWeightChange(text: $0) },
            onDateChange: { viewModel.onDateChange(date: $0) },
            onTimeChange: { viewModel.onTimeChange(hour: $0, minute: $1) },
            onCommentChange: { viewModel.onCommentChange(text: $0) },
            onSaveClick: { viewModel.save(onSaved: onBackClick) },
            onOpenSettings: onOpenSettings,
            onBackClick: onBackClick,
            onOpenExercisePicker: onOpenExercisePicker
        )
    }
}
