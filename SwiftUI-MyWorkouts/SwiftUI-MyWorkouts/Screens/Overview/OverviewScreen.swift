import SharedKit
import SwiftUI

// MARK: - UiState хаба (selectedTab + visibleTabs, паритет OverviewUiState.kt)

/// UI State хаба вкладок обзора (паритет selectedTab/visibleTabs
/// OverviewUiState.kt): вкладка сбрасывается на первую видимую, когда
/// сохранённая скрыта настройками.
struct OverviewHubUiState {
    /// Видимая выбранная вкладка.
    var selectedTab: OverviewTab = .stats

    /// Вкладки, включённые в настройках (порядок enum).
    var visibleTabs: [OverviewTab] = OverviewTab.entries
}

// MARK: - Hub-ViewModel (небольшой владелец выбора вкладки, design D3)

/// Небольшой hub-VM вкладок обзора — владельная часть сплита
/// `OverviewViewModel` (design D3): подписка на видимость вкладок и
/// сохранённую вкладку DataStore, выбор вкладки с persist (паритет
/// selectTab → lastOverviewTab — восстановление после пересоздания
/// процесса). Живёт рядом с OverviewScreen (в списке файлов пакета
/// отдельного hub-VM-файла нет).
@Observable
final class OverviewHubViewModel {
    private(set) var uiState = OverviewHubUiState()

    private let dataStore: AppSettingsDataStore
    private let analyticsProvider: AnalyticsProvider

    private let visibilityCollector = ReactiveFlowCollector()
    private let savedTabCollector = ReactiveFlowCollector()

    private var visibility: [OverviewTab: Bool]?
    private var savedTab: OverviewTab = .stats

    init(
        dataStore: AppSettingsDataStore,
        analyticsProvider: AnalyticsProvider
    ) {
        self.dataStore = dataStore
        self.analyticsProvider = analyticsProvider
        // Все свойства инициализированы — можно замыкать self.
        visibilityCollector.onValue = { [weak self] value in
            guard let self else { return }
            visibility = (value as? NSDictionary) as? [OverviewTab: Bool] ?? [:]
            refresh()
        }
        dataStore.overviewTabVisibility.collect(collector: visibilityCollector) { _ in }
        savedTabCollector.onValue = { [weak self] value in
            guard let self else { return }
            savedTab = (value as? OverviewTab) ?? .stats
            refresh()
        }
        dataStore.lastOverviewTab.collect(collector: savedTabCollector) { _ in }
    }

    deinit {
        visibilityCollector.isStopped = true
        savedTabCollector.isStopped = true
    }

    /// Выбирает вкладку: аналитика (`stats|records|activity`), затем запись
    /// в DataStore (паритет selectTab OverviewViewModel.kt).
    func selectTab(_ tab: OverviewTab) {
        analyticsProvider.log(event: .UserAction(
            action: .SELECT_OVERVIEW_TAB,
            value: tab.name.lowercased()
        ))
        dataStore.setLastOverviewTab(tab: tab) { _ in }
    }

    // MARK: - Приватно

    /// Валидация вкладки: сохранённая, если видима, иначе первая видимая
    /// (spec «Сохранённая вкладка скрыта настройками»).
    private func refresh() {
        guard let visibility else { return }
        let visibleTabs = OverviewTab.entries.filter { visibility[$0] ?? true }
        let selectedTab = visibleTabs.contains(savedTab) ? savedTab : (visibleTabs.first ?? .stats)
        uiState = OverviewHubUiState(selectedTab: selectedTab, visibleTabs: visibleTabs)
    }
}

// MARK: - Экран «Обзор»

/// Экран «Обзор» (паритет OverviewScreen.kt): VM-обёртка — подписка на
/// hub-VM и под-VM трёх вкладок; вся вёрстка — OverviewScreenContent.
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
                    String(localized: "overview_title"),
                    selection: Binding(
                        get: { hubState.selectedTab },
                        set: onSelectTab
                    )
                ) {
                    ForEach(hubState.visibleTabs, id: \.name) { tab in
                        Text(NSLocalizedString(tab.labelKey, comment: "")).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
            } else if let singleTab = hubState.visibleTabs.first {
                // Единственная видимая вкладка: подзаголовок в шапке.
                Text(NSLocalizedString(singleTab.labelKey, comment: ""))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
            tabContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle(String(localized: "overview_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .accessibilityLabel(String(localized: "a11y_overview_settings"))
                }
            }
        }
    }

    /// Контент выбранной вкладки (паритет when selectedTab OverviewScreen.kt).
    @ViewBuilder
    private var tabContent: some View {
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

// MARK: - Ключи названий вкладок (паритет DomainEnumLabels.kt)

private extension OverviewTab {
    /// Ключ названия вкладки обзора.
    var labelKey: String {
        switch self {
        case .stats: "overview_tab_stats"
        case .records: "overview_tab_records"
        default: "overview_tab_activity"
        }
    }
}

// MARK: - Превью (светлая + тёмная, locale ru; одно состояние — одно превью)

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
        hubState = demoHubState(selectedTab: selectedTab, visibleTabs: visibleTabs)
        statsState = demoStatsState(period: .week, windowOffset: statsWindowOffset)
        recordsState = RecordsUiState(mode: .perSet, records: demoRecords)
        activityState = ActivityUiState(
            streakDays: 14,
            recordStreakDays: 21,
            period: .month,
            heatmap: demoHeatmap(period: .month)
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

#Preview("Обзор — вкладка «Статистика» (светлая)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Статистика» (тёмная)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats)
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Рекорды» (светлая)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .records)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Рекорды» (тёмная)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .records)
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Активность» (светлая)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .activity)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — вкладка «Активность» (тёмная)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .activity)
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — единственная вкладка: пикер скрыт (светлая)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats, visibleTabs: [.stats])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — единственная вкладка: пикер скрыт (тёмная)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats, visibleTabs: [.stats])
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — «Статистика» на прошлом окне (светлая)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats, statsWindowOffset: 1)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Обзор — «Статистика» на прошлом окне (тёмная)") {
    NavigationStack {
        OverviewScreenPreviewContainer(selectedTab: .stats, statsWindowOffset: 1)
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
