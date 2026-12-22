import SharedKit
import SwiftUI

/// «Оформление».
struct AppearanceRouteView: View {
    @State private var viewModel: LazyRouteVM<AppearanceViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            AppearanceViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        AppearanceScreen(viewModel: viewModel.value)
    }
}
