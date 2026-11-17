import FirebaseCrashlytics
import Foundation
import SharedKit

/// Seam над Crashlytics для тестов FirebaseCrashReporter (контракт
/// пакетов 1↔2, tasks.md 3.2): setCustomKey + запись ошибки.
protocol CrashlyticsRecording {
    func setCustomValue(_ value: String, forKey key: String)
    func record(_ error: Error)
}

/// Реальная обёртка Firebase Crashlytics (release): на тесты не ходит,
/// паритет примечания «на JVM не тестируется» в FirebaseCrashReporter.kt.
final class RealCrashlyticsRecorder: CrashlyticsRecording {
    func setCustomValue(_ value: String, forKey key: String) {
        Crashlytics.crashlytics().setCustomValue(value, forKey: key)
    }

    func record(_ error: Error) {
        Crashlytics.crashlytics().record(error: error)
    }
}

/// Firebase-реализация порта `CrashReporter` (release, паритет
/// FirebaseCrashReporter.kt — тело бывшего `CrashlyticsHelper`): custom
/// key `error_message` с контекстом операции + запись исключения.
/// KotlinThrowable не является Swift-Error — в Crashlytics уходит
/// NSError (`asError()`, домен = имя класса Throwable, тот же приём,
/// что `error_domain` события app_error). Реализация обязана поглощать
/// собственные ошибки: вызовы SDK не бросают.
final class FirebaseCrashReporter: CrashReporter {
    /// Кастомный ключ Crashlytics с контекстом операции (паритет KEY_ERROR_MESSAGE).
    private static let keyErrorMessage = "error_message"

    private let crashlytics: CrashlyticsRecording

    init(crashlytics: CrashlyticsRecording = RealCrashlyticsRecorder()) {
        self.crashlytics = crashlytics
    }

    func logException(throwable: KotlinThrowable, message: String?) {
        if let message {
            crashlytics.setCustomValue(message, forKey: Self.keyErrorMessage)
        }
        crashlytics.record(throwable.asError())
    }
}

/// Swift-реализация порта `ReviewFlowLauncher` (tasks.md 3.3, design D2):
/// ставит флаг запроса в [ReviewRequestService] — фактический показ
/// системной формы выполняет view-модификатор `.reviewRequestHandling()`
/// на корне через `@Environment(\.requestReview)`. Исход запуска — всегда
/// Shown: SDK не сообщает ни показ, ни сбои, классифицировать нечего
/// (паритет github-ветки flavor-реализаций Android); на момент
/// completionHandler'а запрос поставлен в очередь, но ещё не показан —
/// исход обесценивается сознательно (решение владельца, паритет Днейсов).
final class StoreReviewFlowLauncher: ReviewFlowLauncher {
    private let service: ReviewRequestService

    init(service: ReviewRequestService) {
        self.service = service
    }

    func launch(completionHandler: @escaping (ReviewFlowOutcome?, Error?) -> Void) {
        service.requestReview()
        completionHandler(ReviewFlowOutcomeShown.shared, nil)
    }
}
