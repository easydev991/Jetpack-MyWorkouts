import SharedKit
import SwiftUI

// MARK: - Hub-ViewModel (небольшой владелец выбора вкладки, design D3)

/// Небольшой hub-VM вкладок обзора — владельная часть сплита
/// `OverviewViewModel` (design D3): подписка на видимость вкладок и
/// сохранённую вкладку DataStore, выбор вкладки с persist (паритет
/// selectTab → lastOverviewTab — восстановление после пересоздания
/// процесса). Класс — в собственном файле
/// `ViewModels/OverviewHubViewModel.swift`.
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
            self.visibility = (value as? NSDictionary) as? [OverviewTab: Bool] ?? [:]
            refresh()
        }
        dataStore.overviewTabVisibility.collect(collector: visibilityCollector) { _ in }
        savedTabCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.savedTab = (value as? OverviewTab) ?? .stats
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
