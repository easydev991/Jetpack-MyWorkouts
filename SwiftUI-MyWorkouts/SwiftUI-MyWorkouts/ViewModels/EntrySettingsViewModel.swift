import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет EntrySettingsUiState.kt)

/// UI State экрана «Настроить экран» (паритет EntrySettingsUiState.kt).
struct EntrySettingsUiState {
    /// Видимость опциональных полей формы записи; отсутствие ключа
    /// трактуется как «поле отображается» (`true`). Дефолт — все включены.
    var visibility: [EntryField: Bool] = EntryField.entries.reduce(into: [:]) {
        $0[$1] = true
    }
}

// MARK: - ViewModel

/// ViewModel экрана «Настроить экран» — паритет EntrySettingsViewModel.kt:
/// читает `AppSettingsDataStore.entryFieldVisibility` реактивно, сохраняет
/// переключения. Аналитика (design D6): `<поле>_on`/`<поле>_off` на каждый
/// тоггл, ровно один `ENABLE_ALL_ENTRY_FIELDS` на «Включить все».
@Observable
final class EntrySettingsViewModel {
    private(set) var uiState = EntrySettingsUiState()

    private let dataStore: AppSettingsDataStore
    private let analyticsProvider: AnalyticsProvider
    private let visibilityCollector = ReactiveFlowCollector()

    init(
        dataStore: AppSettingsDataStore,
        analyticsProvider: AnalyticsProvider
    ) {
        self.dataStore = dataStore
        self.analyticsProvider = analyticsProvider
        // Все свойства инициализированы — можно замыкать self. Kotlin Map
        // приходит как NSDictionary: ключ EntryField, значение NSNumber(Bool).
        visibilityCollector.onValue = { [weak self] value in
            guard let self else { return }
            uiState.visibility = (value as? NSDictionary) as? [EntryField: Bool] ?? [:]
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        dataStore.entryFieldVisibility.collect(collector: visibilityCollector) { _ in }
    }

    deinit {
        visibilityCollector.isStopped = true
    }

    /// Переключает видимость поля: аналитика, затем запись в DataStore.
    func setFieldVisible(field: EntryField, visible: Bool) {
        analyticsProvider.log(event: .UserAction(
            action: .TOGGLE_ENTRY_FIELD_VISIBILITY,
            value: "\(field.name.lowercased())_\(visible ? "on" : "off")"
        ))
        dataStore.setFieldVisible(field: field, visible: visible) { _ in }
    }

    /// Включает все поля: один общий ивент до записи, отдельные toggle-ивенты
    /// не логируются (design D6).
    func enableAll() {
        analyticsProvider.log(event: .UserAction(
            action: .ENABLE_ALL_ENTRY_FIELDS,
            value: nil
        ))
        dataStore.setAllFieldsVisible { _ in }
    }
}
