import SharedKit
import SwiftUI

// MARK: - Экран выбора упражнения (VM-обёртка, паритет ExercisePickerScreen.kt)

/// Экран выбора упражнения для формы записи (exercise-picker-screen):
/// VM-обёртка над `ExercisePickerViewModel` (design D2) — подписка на
/// состояние и колбэки; вся верстка — в `ExercisePickerScreenContent`
/// (соседний файл). Системная back-кнопка и свайп — стандарт (design D6).
struct ExercisePickerScreen: View {
    @State private var viewModel: ExercisePickerViewModel
    let onPick: (Int64) -> Void
    let onCreateClick: () -> Void

    init(
        viewModel: ExercisePickerViewModel,
        onPick: @escaping (Int64) -> Void,
        onCreateClick: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onPick = onPick
        self.onCreateClick = onCreateClick
    }

    var body: some View {
        ExercisePickerScreenContent(
            query: Binding(
                get: { viewModel.query },
                set: { viewModel.onQueryChange(text: $0) }
            ),
            exercises: viewModel.exercises,
            isLoaded: viewModel.isLoaded,
            selectedExerciseId: viewModel.selectedExerciseId,
            onPick: onPick,
            onCreateClick: onCreateClick
        )
    }
}
