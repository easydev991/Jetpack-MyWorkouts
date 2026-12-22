import SharedKit
import SwiftUI

/// «Настройки записи».
struct EntrySettingsRouteView: View {
    @State private var viewModel: LazyRouteVM<EntrySettingsViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            EntrySettingsViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        EntrySettingsScreen(viewModel: viewModel.value)
    }
}
