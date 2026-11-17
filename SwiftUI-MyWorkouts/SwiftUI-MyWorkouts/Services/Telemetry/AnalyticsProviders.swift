import FirebaseAnalytics
import Foundation
import SharedKit

/// Точка поставки событий аналитики (паритет
/// app/src/main/java/com/myworkouts/analytics/AnalyticsProvider.kt).
/// Реализации: Firebase (release) и Noop (debug/тесты) — выбор в
/// AppDependencies по `#if DEBUG` (паритет BuildConfig.DEBUG в
/// MainActivity.kt); в VM инъекция параметром для перехвата в тестах.
protocol AnalyticsProvider {
    /// Логирует событие аналитики.
    func log(event: AnalyticsEvent)
}

/// Noop-провайдер для debug и тестовых окружений (паритет
/// NoopAnalyticsProvider.kt): не выполняет никаких действий при
/// логировании событий.
final class NoopAnalyticsProvider: AnalyticsProvider {
    func log(event _: AnalyticsEvent) {}
}

/// Seam над Firebase Analytics для тестов FirebaseAnalyticsProvider
/// (контракт пакетов 1↔2, tasks.md 3.2): реальные вызовы SDK изолированы
/// в [RealFirebaseAnalyticsLogger], маппинг событий тестируется против
/// мока этого протокола.
protocol FirebaseAnalyticsLogging {
    func logEvent(_ name: String, parameters: [String: String]?)
}

/// Реальная обёртка Firebase Analytics (release): на тесты не ходит,
/// паритет примечания «на JVM не тестируется» в FirebaseAnalyticsProvider.kt.
final class RealFirebaseAnalyticsLogger: FirebaseAnalyticsLogging {
    func logEvent(_ name: String, parameters: [String: String]?) {
        Analytics.logEvent(name, parameters: parameters)
    }
}

/// Firebase-провайдер аналитики (release, паритет FirebaseAnalyticsProvider.kt):
/// wire-значения — rawValue кейсов (имена Kotlin-констант, аналог `.name`
/// на JVM). Вызовы Firebase SDK не бросают — телеметрия не прерывает
/// пользовательский сценарий (спека «Безопасность вызовов телеметрии»).
final class FirebaseAnalyticsProvider: AnalyticsProvider {
    private let logger: FirebaseAnalyticsLogging

    init(logger: FirebaseAnalyticsLogging = RealFirebaseAnalyticsLogger()) {
        self.logger = logger
    }

    func log(event: AnalyticsEvent) {
        switch event {
        case let .ScreenView(screen):
            logger.logEvent(
                AnalyticsEventScreenView,
                parameters: [AnalyticsParameterScreenName: screen.rawValue]
            )
        case let .UserAction(action, value):
            var parameters = ["action": action.rawValue]
            if let value {
                parameters["value"] = value
            }
            logger.logEvent("user_action", parameters: parameters)
        case let .AppError(operation, throwable):
            // error_domain — аналог javaClass.name (tasks.md 3.3)
            logger.logEvent(
                "app_error",
                parameters: [
                    "operation": operation.rawValue,
                    "error_domain": NSStringFromClass(type(of: throwable))
                ]
            )
        case let .ReviewAutoRequest(outcome, errorType):
            var parameters = ["outcome": outcome.rawValue]
            if let errorType {
                parameters["error_type"] = errorType.name
            }
            logger.logEvent("review_auto_request", parameters: parameters)
        }
    }
}
