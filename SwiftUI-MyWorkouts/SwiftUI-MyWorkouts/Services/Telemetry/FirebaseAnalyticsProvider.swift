import FirebaseAnalytics
import Foundation
import SharedKit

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
