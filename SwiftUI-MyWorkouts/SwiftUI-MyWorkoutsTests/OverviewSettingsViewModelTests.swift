import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `OverviewSettingsViewModel` (tasks.md 6.1, паритет
/// `OverviewSettingsViewModelTest.kt`): дефолт all-visible, тоггл off/on
/// с логом и записью, guard выключения последней включённой вкладки,
/// enableAll — один ивент и одна запись, последовательные эмиссии флоу.
///
/// DataStore — фейк `OverviewTabVisibilityStore` в памяти: реальный
/// `AppSettingsDataStore` на temp-файле из Swift не собрать — Kotlin-фабрика
/// `PreferenceDataStoreFactory` в ObjC-заголовке SharedKit не экспортирована
/// (единственная видимая поверхность — `AppSettingsDataStore(dataStore:)`,
/// а сам Preferences-DataStore собрать нечем); файл приложения
/// `appearance_prefs` вдобавок занят host-app singleton'ом. Аналитика —
/// общий `RecordingAnalyticsProvider` таргета.
@MainActor
@Suite("Настройки обзора — ViewModel")
struct OverviewSettingsViewModelTests {
    /// Окно ожидания отсутствующих эффектов (guard): реактивные обновления
    /// асинхронны, отрицательная проверка требует времени на settle.
    private static let settleNanoseconds: UInt64 = 300_000_000

    // MARK: - Кейс параметризации тоггла

    /// Пара «направление тоггла → ожидаемое значение события» (навык
    /// swift-testing (проектный навык): параметризация структурой-кейсом, не private).
    struct ToggleDirectionCase {
        let visible: Bool
        let expectedValue: String

        static let cases = [
            ToggleDirectionCase(visible: false, expectedValue: "records_off"),
            ToggleDirectionCase(visible: true, expectedValue: "records_on")
        ]
    }

    // MARK: - Фикстуры

    /// Все вкладки включены — стартовое состояние по умолчанию.
    private var allVisible: [OverviewTab: Bool] {
        OverviewTab.entries.reduce(into: [:]) { $0[$1] = true }
    }

    /// Фейковый Flow видимости: текущее значение на collect (семантика
    /// StateFlow ядра), эмиссии при изменении, коллектор снимается
    /// sentinel-ошибкой из emit (паритет Kotlin-флоу).
    private final class FakeVisibilityFlow: NSObject, Flow {
        private final class Subscription {
            weak var collector: AnyObject?
            let onCollectEnd: ((any Error)?) -> Void

            init(collector: AnyObject, onCollectEnd: @escaping ((any Error)?) -> Void) {
                self.collector = collector
                self.onCollectEnd = onCollectEnd
            }
        }

        private var subscriptions: [Subscription] = []
        private var currentValue: Any?

        func collect(collector: any FlowCollector, completionHandler: @escaping ((any Error)?) -> Void) {
            let subscription = Subscription(collector: collector as AnyObject, onCollectEnd: completionHandler)
            subscriptions.append(subscription)
            emitCurrent(to: subscription)
        }

        /// Новое значение хранилища — эмиссия всем живым коллекторам.
        func notify(value: Any?) {
            currentValue = value
            for subscription in subscriptions {
                emitCurrent(to: subscription)
            }
        }

        private func emitCurrent(to subscription: Subscription) {
            guard let collector = subscription.collector as? (any FlowCollector) else { return }
            collector.emit(value: currentValue) { [weak self] error in
                guard let self else { return }
                if error != nil {
                    // Коллектор остановил сбор (sentinel first-value) — collect завершён.
                    subscription.onCollectEnd(error)
                    subscriptions.removeAll { $0 === subscription }
                }
            }
        }
    }

    /// Фейковое хранилище видимости вкладок (паритет mockk-стаба
    /// `overviewTabVisibility` Android-теста): словарь в памяти, записи
    /// фиксируются списком вызовов, изменение — эмиссия флоу.
    final class FakeVisibilityStore: OverviewTabVisibilityStore {
        private(set) var setCalls: [(tab: OverviewTab, visible: Bool)] = []
        private(set) var enableAllCount = 0
        private(set) var visibility: [OverviewTab: Bool]
        private let flow = FakeVisibilityFlow()

        init(visibility: [OverviewTab: Bool]) {
            self.visibility = visibility
            flow.notify(value: visibility as NSDictionary)
        }

        var overviewTabVisibility: any Flow {
            flow
        }

        func setOverviewTabVisible(
            tab: OverviewTab,
            visible: Bool,
            completionHandler: @escaping ((any Error)?) -> Void
        ) {
            setCalls.append((tab, visible))
            visibility[tab] = visible
            flow.notify(value: visibility as NSDictionary)
            completionHandler(nil)
        }

        func setAllOverviewTabsVisible(completionHandler: @escaping ((any Error)?) -> Void) {
            enableAllCount += 1
            visibility = OverviewTab.entries.reduce(into: [:]) { $0[$1] = true }
            flow.notify(value: visibility as NSDictionary)
            completionHandler(nil)
        }

        /// Тестовая правка состояния мимо записи (паритет присваивания
        /// `visibilityFlow.value` в Android-тесте).
        func setVisibility(_ new: [OverviewTab: Bool]) {
            visibility = new
            flow.notify(value: new as NSDictionary)
        }
    }

    /// Ждёт условие на MainActor (обновления состояния приходят из
    /// Task { @MainActor } коллектора реактивного потока; замыкание —
    /// неэскейпящее, наследует изоляцию вызывающего теста).
    private func waitUntil(
        _ message: String,
        timeout: TimeInterval = 10,
        _ condition: () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Comment(rawValue: message))
    }

    /// Ровно один user_action с указанным значением (состав событий —
    /// предмет проверок Android-паритета).
    private func singleEvent(
        _ analytics: RecordingAnalyticsProvider,
        action: AnalyticsEvent.UserActionType,
        value: String?
    ) -> Bool {
        guard analytics.events.count == 1,
              case let .UserAction(logged, loggedValue) = analytics.events[0]
        else { return false }
        return logged == action && loggedValue == value
    }

    // MARK: - Дефолт (паритет ui_state_when_defaults_then_all_tabs_visible)

    @Test("Дефолт: все вкладки видимы, hasAnyDisabled = false")
    func uiStateDefaultsToAllTabsVisible() async throws {
        let store = FakeVisibilityStore(visibility: allVisible)
        let analytics = RecordingAnalyticsProvider()
        let viewModel = OverviewSettingsViewModel(store: store, analyticsProvider: analytics)

        try await waitUntil("Дефолт: все вкладки видимы") {
            viewModel.uiState.visibility == allVisible
        }

        #expect(!viewModel.uiState.hasAnyDisabled, "hasAnyDisabled = false при всех включённых")
    }

    // MARK: - Тоггл с логом и записью (паритет set_tab_visible_тестов)

    @Test("Тоггл вкладки логирует <вкладка>_<on|off> и записывает видимость", arguments: ToggleDirectionCase.cases)
    func setTabVisibleLogsAndWrites(toggleCase: ToggleDirectionCase) async throws {
        let store = FakeVisibilityStore(visibility: allVisible)
        let analytics = RecordingAnalyticsProvider()
        let viewModel = OverviewSettingsViewModel(store: store, analyticsProvider: analytics)

        viewModel.setTabVisible(tab: .records, visible: toggleCase.visible)

        try await waitUntil("Запись в хранилище выполнена") {
            store.setCalls.count == 1
        }
        #expect(store.setCalls[0].tab == .records, "Запись для вкладки RECORDS")
        #expect(store.setCalls[0].visible == toggleCase.visible, "Записано значение тоггла")
        #expect(
            singleEvent(analytics, action: .TOGGLE_OVERVIEW_TAB_VISIBILITY, value: toggleCase.expectedValue),
            "Тоггл логирует один UserAction(TOGGLE_OVERVIEW_TAB_VISIBILITY, \(toggleCase.expectedValue))"
        )
    }

    // MARK: - Guard (паритет set_tab_visible_when_last_visible_tab_then_guard_ignores)

    @Test("Guard: выключение последней включённой вкладки игнорируется")
    func setTabVisibleIgnoresDisablingLastVisibleTab() async throws {
        // Включена только «Статистика» (spec «Выключение последней вкладки
        // игнорируется»).
        let store = FakeVisibilityStore(visibility: allVisible.with(all: false, except: [.stats]))
        let analytics = RecordingAnalyticsProvider()
        let viewModel = OverviewSettingsViewModel(store: store, analyticsProvider: analytics)

        viewModel.setTabVisible(tab: .stats, visible: false)
        try await Task.sleep(nanoseconds: Self.settleNanoseconds)

        #expect(store.setCalls.isEmpty, "Guard: записи в хранилище нет")
        #expect(analytics.events.isEmpty, "Guard: выключение последней вкладки не логирует событие")
    }

    // MARK: - enableAll (паритет enable_all_then_single_event_and_single_write)

    @Test("enableAll: один общий ивент и одна запись, без toggle-ивентов")
    func enableAllLogsSingleEventAndWritesOnce() throws {
        let store = FakeVisibilityStore(visibility: allVisible)
        let analytics = RecordingAnalyticsProvider()
        let viewModel = OverviewSettingsViewModel(store: store, analyticsProvider: analytics)

        viewModel.enableAll()

        let event = try #require(analytics.events.first, "Ожидался ивент enableAll")
        #expect(analytics.events.count == 1, "Ровно один общий ивент")
        guard case let .UserAction(logged, value) = event else {
            Issue.record("Ожидался UserAction, получено: \(event)")
            return
        }
        #expect(logged == .ENABLE_ALL_OVERVIEW_TABS, "Ивент ENABLE_ALL_OVERVIEW_TABS")
        #expect(value == nil, "Без value")
        #expect(store.enableAllCount == 1, "Одна запись setAllOverviewTabsVisible")
        #expect(store.setCalls.isEmpty, "Отдельных toggle-записей нет")
    }

    // MARK: - Последовательные эмиссии (паритет ui_state_when_flow_emits_sequentially)

    @Test("Последовательные эмиссии флоу: финальное состояние отражает последнюю")
    func uiStateReflectsLastSequentialEmission() async throws {
        let store = FakeVisibilityStore(visibility: allVisible)
        let analytics = RecordingAnalyticsProvider()
        let viewModel = OverviewSettingsViewModel(store: store, analyticsProvider: analytics)
        try await waitUntil("Стартовое состояние получено") {
            viewModel.uiState.visibility == allVisible
        }

        // Две скрыты → одна.
        store.setVisibility(allVisible.with(all: false, except: [.stats]))
        try await waitUntil("Промежуточная эмиссия отражена") {
            viewModel.uiState.visibility[.activity] == false
                && viewModel.uiState.visibility[.records] == false
        }

        // RECORDS снова видна.
        store.setVisibility(allVisible.with(all: false, except: [.stats, .records]))
        try await waitUntil("Финальное состояние отражает последнюю эмиссию") {
            viewModel.uiState.visibility[.activity] == false
                && viewModel.uiState.visibility[.records] == true
        }
        #expect(viewModel.uiState.hasAnyDisabled, "Осталась одна выключенная")
    }
}

/// Хелперы словарей видимости для тестов.
private extension [OverviewTab: Bool] {
    /// Все вкладки в значении `enabled`, кроме перечисленных.
    func with(all enabled: Bool, except tabs: [OverviewTab]) -> [OverviewTab: Bool] {
        reduce(into: [:]) { result, pair in
            result[pair.key] = tabs.contains(pair.key) ? !enabled : enabled
        }
    }
}
