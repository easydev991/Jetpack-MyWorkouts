import Foundation
import SharedKit

// MARK: - Видимость вкладки «Упражнения» (паритет RootScreen.kt:119)

/// Реактивная видимость вкладки «Упражнения» (tasks.md 6.4, паритет
/// `dataStore.showExercisesTab.collectAsState(initial = false)`,
/// RootScreen.kt:119-120): DataStore-флоу → @Observable-состояние корня.
/// Настройка меняется тоглом на MoreScreen; фильтр табов корня —
/// [RootTab.visibleTabs].
@Observable
final class ExercisesTabVisibility {
    /// Дефолт — паритет `collectAsState(initial = false)`: до первой
    /// эмиссии вкладка скрыта; флоу DataStore эмитит значение сразу.
    private(set) var showExercisesTab = false

    private let collector = ReactiveFlowCollector()

    init(dataStore: AppSettingsDataStore) {
        // Kotlin Boolean приходит в Swift как NSNumber (бридж
        // KotlinBoolean, прецедент ExercisesViewModel.swift:185).
        collector.onValue = { [weak self] value in
            guard let self else { return }
            self.showExercisesTab = (value as? NSNumber)?.boolValue ?? false
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        dataStore.showExercisesTab.collect(collector: collector) { _ in }
    }

    deinit {
        collector.isStopped = true
    }
}
