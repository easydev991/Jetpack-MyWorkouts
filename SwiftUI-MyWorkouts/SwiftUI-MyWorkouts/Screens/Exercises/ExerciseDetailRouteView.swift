import SharedKit
import SwiftUI

/// Детали упражнения (просмотр, tasks.md 3.4).
struct ExerciseDetailRouteView: View {
    @State private var viewModel: LazyRouteVM<ExerciseDetailViewModel>
    private let exerciseId: Int64
    private let path: Binding<[Route]>
    /// Лог `EDIT` в точке навигации к редактору (паритет
    /// NavDestinationsExercises.kt, EntryDetail-канон).
    private let analyticsProvider: AnalyticsProvider

    init(exerciseId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: LazyRouteVM {
            ExerciseDetailViewModel(
                repository: dependencies.repository,
                exerciseId: exerciseId,
                analyticsProvider: dependencies.analyticsProvider,
                crashReporter: dependencies.crashReporter
            )
        })
        self.exerciseId = exerciseId
        self.path = path
        self.analyticsProvider = dependencies.analyticsProvider
    }

    var body: some View {
        ExerciseDetailScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() },
            onEditClick: {
                analyticsProvider.log(event: .UserAction(action: .EDIT, value: nil))
                path.wrappedValue.append(.exerciseCreate(exerciseId: exerciseId))
            }
        )
    }
}
