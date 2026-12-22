import SharedKit
import SwiftUI

/// Экран «Обзор» (хаб + 4 под-VM).
struct OverviewRouteView: View {
    /// Набор VM экрана «Обзор» — собирается лениво, одним блоком.
    private struct OverviewVMs {
        let hub: OverviewHubViewModel
        let stats: StatsViewModel
        let records: RecordsViewModel
        let activity: ActivityViewModel

        init(dependencies: AppDependencies) {
            self.hub = OverviewHubViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
            self.stats = StatsViewModel(
                repository: dependencies.repository,
                analyticsProvider: dependencies.analyticsProvider
            )
            self.records = RecordsViewModel(
                repository: dependencies.repository,
                analyticsProvider: dependencies.analyticsProvider
            )
            self.activity = ActivityViewModel(
                repository: dependencies.repository,
                analyticsProvider: dependencies.analyticsProvider
            )
        }
    }

    @State private var vms: LazyRouteVM<OverviewVMs>
    private let path: Binding<[Route]>

    init(dependencies: AppDependencies, path: Binding<[Route]>) {
        _vms = State(initialValue: LazyRouteVM {
            OverviewVMs(dependencies: dependencies)
        })
        self.path = path
    }

    var body: some View {
        let overview = vms.value
        OverviewScreen(
            hubViewModel: overview.hub,
            statsViewModel: overview.stats,
            recordsViewModel: overview.records,
            activityViewModel: overview.activity,
            onOpenSettings: { path.wrappedValue.append(.overviewSettings) }
        )
    }
}
