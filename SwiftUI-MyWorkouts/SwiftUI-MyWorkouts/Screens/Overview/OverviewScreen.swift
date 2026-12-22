import SharedKit
import SwiftUI

// MARK: - Экран «Обзор»

/// Экран «Обзор» (паритет OverviewScreen.kt): VM-обёртка — подписка на
/// hub-VM и под-VM трёх вкладок; вся вёрстка — в `OverviewScreenContent`
/// (соседний файл).
struct OverviewScreen: View {
    @State private var hubViewModel: OverviewHubViewModel
    @State private var statsViewModel: StatsViewModel
    @State private var recordsViewModel: RecordsViewModel
    @State private var activityViewModel: ActivityViewModel

    let onOpenSettings: () -> Void

    init(
        hubViewModel: OverviewHubViewModel,
        statsViewModel: StatsViewModel,
        recordsViewModel: RecordsViewModel,
        activityViewModel: ActivityViewModel,
        onOpenSettings: @escaping () -> Void
    ) {
        _hubViewModel = State(initialValue: hubViewModel)
        _statsViewModel = State(initialValue: statsViewModel)
        _recordsViewModel = State(initialValue: recordsViewModel)
        _activityViewModel = State(initialValue: activityViewModel)
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        OverviewScreenContent(
            hubState: hubViewModel.uiState,
            statsState: statsViewModel.uiState,
            recordsState: recordsViewModel.uiState,
            activityState: activityViewModel.uiState,
            onSelectTab: { hubViewModel.selectTab($0) },
            onStatsPeriodChange: { statsViewModel.selectStatsPeriod($0) },
            onStatsCategoryClick: { statsViewModel.selectStatsCategory($0) },
            onStatsWindowChange: { statsViewModel.selectStatsWindow(offset: $0) },
            onRecordsModeChange: { recordsViewModel.selectRecordsMode($0) },
            onActivityPeriodChange: { activityViewModel.selectActivityPeriod($0) },
            onOpenSettings: onOpenSettings
        )
    }
}
