import SharedKit
import SwiftUI

/// Вёрстка экрана «Обзор» (паритет OverviewScreenBody, превью-способна без
/// VM): заголовок + шестерёнка настроек, сегмент-пикер по видимым вкладкам
/// (паритет SecondaryTabRow) и контент выбранной вкладки. Меньше двух
/// видимых вкладок — пикер скрыт, вместо него подзаголовок с названием
/// единственной вкладки (паритет title-sub макета).
struct OverviewScreenContent: View {
    let hubState: OverviewHubUiState
    let statsState: StatsUiState
    let recordsState: RecordsUiState
    let activityState: ActivityUiState

    var onSelectTab: (OverviewTab) -> Void = { _ in }
    var onStatsPeriodChange: (StatsPeriod) -> Void = { _ in }
    var onStatsCategoryClick: (String?) -> Void = { _ in }
    var onStatsWindowChange: (Int) -> Void = { _ in }
    var onRecordsModeChange: (RecordsMode) -> Void = { _ in }
    var onActivityPeriodChange: (ActivityPeriod) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if hubState.visibleTabs.count >= 2 {
                Picker(
                    String(localized: .overviewTitle),
                    selection: Binding(
                        get: { hubState.selectedTab },
                        set: onSelectTab
                    )
                ) {
                    ForEach(hubState.visibleTabs, id: \.name) { tab in
                        Text(String(localized: String.LocalizationValue(tab.labelKey))).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
            } else if let singleTab = hubState.visibleTabs.first {
                // Единственная видимая вкладка: подзаголовок в шапке.
                Text(String(localized: String.LocalizationValue(singleTab.labelKey)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
            tabContentView
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle(String(localized: .overviewTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .accessibilityLabel(String(localized: .a11YOverviewSettings))
                }
            }
        }
    }
}

// MARK: - Фрагменты верстки

private extension OverviewScreenContent {
    /// Контент выбранной вкладки (паритет when selectedTab OverviewScreen.kt).
    @ViewBuilder
    var tabContentView: some View {
        switch hubState.selectedTab {
        case .stats:
            StatsScreen(
                state: statsState,
                onPeriodChange: onStatsPeriodChange,
                onCategoryClick: onStatsCategoryClick,
                onWindowChange: onStatsWindowChange
            )
        case .records:
            RecordsScreen(
                state: recordsState,
                onModeChange: onRecordsModeChange
            )
        default:
            ActivityScreen(
                state: activityState,
                onPeriodChange: onActivityPeriodChange
            )
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru; одно состояние — одно превью)

/// Демо-состояние хаба (паритет OverviewTabPreview).
private func demoHubState(
    selectedTab: OverviewTab,
    visibleTabs: [OverviewTab] = OverviewTab.entries
) -> OverviewHubUiState {
    OverviewHubUiState(selectedTab: selectedTab, visibleTabs: visibleTabs)
}

private struct OverviewScreenPreviewContainer: View {
    let hubState: OverviewHubUiState
    let statsState: StatsUiState
    let recordsState: RecordsUiState
    let activityState: ActivityUiState

    init(
        selectedTab: OverviewTab,
        visibleTabs: [OverviewTab] = OverviewTab.entries,
        statsWindowOffset: Int = 0
    ) {
        self.hubState = demoHubState(selectedTab: selectedTab, visibleTabs: visibleTabs)
        self.statsState = OverviewDemoData.demoStatsState(period: .week, windowOffset: statsWindowOffset)
        self.recordsState = RecordsUiState(mode: .perSet, records: demoRecords)
        self.activityState = ActivityUiState(
            streakDays: 14,
            recordStreakDays: 21,
            period: .month,
            heatmap: OverviewDemoData.demoHeatmap(period: .month)
        )
    }

    var body: some View {
        OverviewScreenContent(
            hubState: hubState,
            statsState: statsState,
            recordsState: recordsState,
            activityState: activityState
        )
    }
}

#Preview("Обзор — вкладка «Статистика»") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Рекорды»") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .records)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Активность»") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .activity)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — единственная вкладка: пикер скрыт") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats, visibleTabs: [.stats])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — «Статистика» на прошлом окне") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats, statsWindowOffset: 1)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
