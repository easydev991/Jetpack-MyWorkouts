import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет AppearanceUiState.kt)

/// UI State экрана «Оформление приложения» (паритет
/// `AppearanceUiState.kt`). `useDynamicColors` не переносится (design
/// D4): Material You не применим на iOS, ключ DataStore
/// `use_dynamic_colors` игнорируется, тогл на экране отсутствует.
struct AppearanceUiState {
    /// Текущая выбранная тема приложения; дефолт — системная.
    var theme: AppTheme = .system
}

// MARK: - ViewModel

/// ViewModel экрана «Оформление приложения» — паритет
/// AppearanceViewModel.kt (tasks.md 6.4): читает тему реактивно из
/// `AppSettingsDataStore.theme`, сохраняет выбор (телеметрия design D10:
/// `SELECT_THEME` со значением light/dark/system). `dataStore: nil` —
/// тестовый seam без DataStore (паттерн опционального dataStore
/// ExercisesViewModel); роут конструирует VM с DataStore composition
/// root'а (environment `AppDependencies`).
@Observable
final class AppearanceViewModel {
    private(set) var uiState = AppearanceUiState()

    private let dataStore: AppSettingsDataStore?
    private let analyticsProvider: AnalyticsProvider
    private let themeCollector = ReactiveFlowCollector()

    init(
        dataStore: AppSettingsDataStore?,
        analyticsProvider: AnalyticsProvider
    ) {
        self.dataStore = dataStore
        self.analyticsProvider = analyticsProvider
        // Все свойства инициализированы — можно замыкать self. Kotlin enum
        // приходит как SharedKitAppTheme.
        themeCollector.onValue = { [weak self] value in
            guard let self else { return }
            uiState.theme = (value as? AppTheme) ?? .system
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        dataStore?.theme.collect(collector: themeCollector) { _ in }
    }

    deinit {
        themeCollector.isStopped = true
    }

    /// Обновляет тему приложения: сохраняет выбор в DataStore.
    func updateTheme(theme: AppTheme) {
        // value — wire-имя темы в lowercase: light/dark/system (design D10)
        analyticsProvider.log(
            event: .UserAction(action: .SELECT_THEME, value: theme.name.lowercased())
        )
        dataStore?.setTheme(theme: theme) { _ in }
    }
}
