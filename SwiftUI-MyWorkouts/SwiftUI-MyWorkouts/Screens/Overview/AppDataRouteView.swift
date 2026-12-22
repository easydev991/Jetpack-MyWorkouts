import SharedKit
import SwiftUI

/// «Данные приложения» (бэкап, удаление).
struct AppDataRouteView: View {
    @State private var viewModel: LazyRouteVM<AppDataViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            AppDataViewModel(
                repository: dependencies.repository,
                dataStore: dependencies.dataStore,
                reviewCountersResetter: DataStoreReviewCountersResetter(
                    dataStore: dependencies.reviewCountersDataStore
                ),
                exportUseCase: dependencies.exportBackupUseCase,
                importUseCase: dependencies.importBackupUseCase,
                analyticsProvider: dependencies.analyticsProvider,
                crashReporter: dependencies.crashReporter
            )
        })
    }

    var body: some View {
        AppDataScreen(viewModel: viewModel.value)
    }
}
