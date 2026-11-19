import Foundation

/// Тип быстрого действия домашнего экрана (quick action лаунчера).
///
/// Маппит системный тип shortcut-а в доменное действие;
/// неизвестные типы отбрасываются.
enum QuickActionType: Equatable {
    /// Добавление новой тренировки (паритет шортката `add_workout`
    /// Android, shortcuts.xml).
    case addWorkout

    /// Идентификатор типа shortcut-а для системного quick action.
    static let addWorkoutIdentifier: String = "com.oleg991.SwiftUI-MyWorkouts.addWorkout"

    /// Создаёт доменное действие по типу shortcut-а
    /// - Parameter shortcutType: строковый тип, пришедший из UIKit
    /// - Returns: `nil`, если тип не распознан
    init?(shortcutType: String) {
        guard shortcutType == Self.addWorkoutIdentifier else { return nil }
        self = .addWorkout
    }
}
