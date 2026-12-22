import SharedKit
import SwiftUI

// MARK: - Экран «Архив» (VM-обёртка, паритет ArchivedExercisesScreen.kt)

/// Экран «Архив» — реактивные списки архивных упражнений и архивных
/// категорий с таб-переключателем (exercises-archive + custom-categories).
/// Не участвует в нижней навигации — пуш-маршрут `.archivedExercises`
/// (паритет `Screen.ArchivedExercises` вне BottomTabs).
///
/// VM-обёртка над `ArchivedExercisesViewModel` (контракт VM — пакет 1,
/// tasks.md 5.1); вся верстка — в `ArchivedExercisesScreenContent`
/// (соседний файл).
struct ArchivedExercisesScreen: View {
    @State private var viewModel: ArchivedExercisesViewModel

    init(viewModel: ArchivedExercisesViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ArchivedExercisesScreenContent(
            uiState: viewModel.uiState,
            onTabSelect: { viewModel.selectTab(tab: $0) },
            onUnarchiveExercise: { viewModel.unarchive(id: $0) },
            onUnarchiveCategory: { viewModel.unarchiveCategory(id: $0) }
        )
    }
}
