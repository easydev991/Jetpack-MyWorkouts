import SharedKit
import SwiftUI

/// «Настройки обзора».
struct OverviewSettingsRouteView: View {
    @State private var viewModel: LazyRouteVM<OverviewSettingsViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            OverviewSettingsViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        OverviewSettingsScreen(viewModel: viewModel.value)
    }
}
