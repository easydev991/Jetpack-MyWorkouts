import OSLog

// MARK: - Общие логгеры приложения

/// Общие логгеры приложения — единая точка `Logger(subsystem:category:)`:
/// один канал описан один раз и используется всеми местами диагностики
/// (namespace по конвенции чистых функций/констант — стилю DurationFormatter).
enum Log {
    /// Канал доставки quick action (холодный configurationForConnecting /
    /// тёплый performActionFor — единственные входы системного события).
    static let quickAction = Logger(
        subsystem: "com.oleg991.SwiftUI-MyWorkouts",
        category: "QuickAction"
    )
}
