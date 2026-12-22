import SharedKit
import SwiftUI

// MARK: - Тема приложения (паритет RootScreen.kt → MyWorkoutsTheme)

/// Реактивная схема темы корня (паритет `appTheme.isDark(systemDark)`
/// в Theme.kt:102 — RootScreen оборачивает контент MaterialTheme):
/// DataStore-флоу `theme` → `ColorScheme?` корня. `nil` — системная
/// схема (`AppTheme.SYSTEM`, дефолт до первой эмиссии).
@Observable
final class AppThemeScheme {
    private(set) var colorScheme: ColorScheme?

    private let collector = ReactiveFlowCollector()

    init(dataStore: AppSettingsDataStore) {
        // Kotlin enum приходит в Swift как SharedKitAppTheme (прецедент
        // AppearanceViewModel.swift:43).
        collector.onValue = { [weak self] value in
            guard let self else { return }
            self.colorScheme = Self.colorScheme(for: (value as? AppTheme) ?? .system)
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        dataStore.theme.collect(collector: collector) { _ in }
    }

    deinit {
        collector.isStopped = true
    }

    /// Единая точка AppTheme→ColorScheme (паритет `AppTheme.isDark`,
    /// AppTheme.kt:27): LIGHT/DARK — принудительная схема, SYSTEM —
    /// nil (схема ОС). Не private: юнит-тест маппинга. KMP-enum в
    /// Swift — ObjC-константы без compile-time exhaustiveness, поэтому
    /// default повторяет SYSTEM (фолбэк на системную для неизвестных).
    static func colorScheme(for theme: AppTheme) -> ColorScheme? {
        switch theme {
        case .light: .light
        case .dark: .dark
        default: nil
        }
    }
}
