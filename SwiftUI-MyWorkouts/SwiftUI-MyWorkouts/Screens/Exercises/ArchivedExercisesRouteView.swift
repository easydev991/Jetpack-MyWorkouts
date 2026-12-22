import SharedKit
import SwiftUI

/// «Архив упражнений».
struct ArchivedExercisesRouteView: View {
    @State private var viewModel: LazyRouteVM<ArchivedExercisesViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            ArchivedExercisesViewModel(
                repository: dependencies.repository,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        ArchivedExercisesScreen(viewModel: viewModel.value)
    }
}
