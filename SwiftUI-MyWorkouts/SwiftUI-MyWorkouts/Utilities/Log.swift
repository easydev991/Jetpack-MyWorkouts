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

    /// Диагностика данных приложения: warmUp composition root'а, внешние
    /// ссылки («Ещё»).
    static let appData = Logger(
        subsystem: "com.oleg991.SwiftUI-MyWorkouts",
        category: "AppData"
    )

    /// Ошибки операций ViewModel: удаление/архивация с FK-защитой и
    /// guard'ом «последний активный».
    static let viewModels = Logger(
        subsystem: "com.oleg991.SwiftUI-MyWorkouts",
        category: "ViewModels"
    )

    /// Канал UI-тестов и скриншот-прогона: UiTestConfigurator,
    /// UiTestSeeder (пишут только под `-uiTest`, оба файла `#if DEBUG`).
    static let uiTest = Logger(
        subsystem: "com.oleg991.SwiftUI-MyWorkouts",
        category: "UiTest"
    )

    // Динамические значения в интерполяциях — по умолчанию private (конвенция
    // pet-репо, README my-tools): privacy: .public — только когда значение
    // само является смыслом сообщения.
}
