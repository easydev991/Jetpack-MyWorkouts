import SharedKit

// MARK: - Хранилище видимости вкладок

/// Хранилище настроек видимости вкладок обзора — три DataStore-точки,
/// нужные VM. Протокол вместо конкретного `AppSettingsDataStore` существует
/// ради unit-тестов guard'а: Preferences-DataStore в Swift не собрать —
/// Kotlin-фабрика `PreferenceDataStoreFactory` в ObjC-заголовке SharedKit
/// не экспортирована, а мокать финальные Kotlin-классы нельзя (design D6).
/// Прод-путь — конформация `AppSettingsDataStore` ниже, без адаптеров.
protocol OverviewTabVisibilityStore: AnyObject {
    /// Flow видимости вкладок: эмиссии NSDictionary
    /// (ключ — OverviewTab, значение — NSNumber(Bool)).
    var overviewTabVisibility: any Flow { get }

    func setOverviewTabVisible(
        tab: OverviewTab,
        visible: Bool,
        completionHandler: @escaping ((any Error)?) -> Void
    )

    func setAllOverviewTabsVisible(completionHandler: @escaping ((any Error)?) -> Void)
}
