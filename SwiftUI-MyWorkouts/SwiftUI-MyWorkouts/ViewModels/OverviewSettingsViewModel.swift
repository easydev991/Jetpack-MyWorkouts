import Foundation
import Observation
import SharedKit

// MARK: - ViewModel

/// ViewModel экрана настроек обзора — паритет OverviewSettingsViewModel.kt
/// (копия EntrySettingsViewModel с guard): выключение последней включённой
/// вкладки игнорируется целиком — ни аналитики, ни записи (spec
/// «Выключение последней вкладки игнорируется»). Текущее состояние guard
/// читается из хранилища свежим collect'ом (паритет Kotlin `first()`).
@Observable
final class OverviewSettingsViewModel {
    private(set) var uiState = OverviewSettingsUiState()

    private let store: any OverviewTabVisibilityStore
    private let analyticsProvider: AnalyticsProvider
    private let visibilityCollector = ReactiveFlowCollector()

    init(
        store: any OverviewTabVisibilityStore,
        analyticsProvider: AnalyticsProvider
    ) {
        self.store = store
        self.analyticsProvider = analyticsProvider
        // Все свойства инициализированы — можно замыкать self. Kotlin Map
        // приходит как NSDictionary: ключ OverviewTab, значение NSNumber(Bool).
        visibilityCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.uiState = OverviewSettingsUiState(
                visibility: (value as? NSDictionary) as? [OverviewTab: Bool] ?? [:]
            )
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        store.overviewTabVisibility.collect(collector: visibilityCollector) { _ in }
    }

    /// Паритетный init поверх ядра (RootView): `AppSettingsDataStore`
    /// конформит [OverviewTabVisibilityStore].
    convenience init(
        dataStore: AppSettingsDataStore,
        analyticsProvider: AnalyticsProvider
    ) {
        self.init(store: dataStore, analyticsProvider: analyticsProvider)
    }

    deinit {
        visibilityCollector.isStopped = true
    }

    /// Переключает видимость вкладки: guard выключения последней включённой
    /// (текущее состояние — из хранилища, не из uiState), затем аналитика
    /// (`<вкладка>_on|<вкладка>_off`, design D11) и запись.
    func setTabVisible(tab: OverviewTab, visible: Bool) {
        Task {
            let current = await (FlowCollectors.firstFlowValue(of: store.overviewTabVisibility) as? NSDictionary)
                as? [OverviewTab: Bool] ?? [:]
            let enabledCount = current.values.filter(\.self).count
            guard visible || enabledCount > 1 else { return }
            analyticsProvider.log(event: .UserAction(
                action: .TOGGLE_OVERVIEW_TAB_VISIBILITY,
                value: "\(tab.name.lowercased())_\(visible ? "on" : "off")"
            ))
            store.setOverviewTabVisible(tab: tab, visible: visible) { _ in }
        }
    }

    /// Включает все вкладки: ровно один общий ивент до записи — отдельные
    /// toggle-ивенты не логируются (design D9); запись — один edit всех
    /// ключей (паритет setAllOverviewTabsVisible).
    func enableAll() {
        analyticsProvider.log(event: .UserAction(
            action: .ENABLE_ALL_OVERVIEW_TABS,
            value: nil
        ))
        store.setAllOverviewTabsVisible { _ in }
    }
}
