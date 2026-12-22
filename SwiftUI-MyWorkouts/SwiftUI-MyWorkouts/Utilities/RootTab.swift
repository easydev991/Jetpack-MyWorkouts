import Foundation

// MARK: - Табы (паритет BottomTabs в Screen.kt)

/// Нижние вкладки в порядке отрисовки слева направо (паритет `BottomTabs`,
/// Screen.kt:223): тренировки → упражнения → ещё. Рантайм-видимость вкладки
/// упражнений (`visibleTabs`, настройка с MoreScreen) — секция 6: сейчас
/// все 3 таба.
enum RootTab: Hashable, CaseIterable {
    case main
    case exercises
    case more

    /// Ключ заголовка вкладки (паритет titleResId BottomTab).
    var titleKey: String {
        switch self {
        case .main: "workouts_title"
        case .exercises: "exercises_title"
        case .more: "more_title"
        }
    }

    /// SF Symbol иконки (паритет icon BottomTab: Home/FitnessCenter/Menu).
    var systemImage: String {
        switch self {
        case .main: "house.fill"
        case .exercises: "dumbbell.fill"
        case .more: "line.3.horizontal"
        }
    }

    /// Видимые вкладки = все минус «Упражнения» при выключенной настройке
    /// (паритет `visibleTabs`, Screen.kt:251).
    static func visibleTabs(showExercisesTab: Bool) -> [RootTab] {
        RootTab.allCases.filter { showExercisesTab || $0 != .exercises }
    }
}
