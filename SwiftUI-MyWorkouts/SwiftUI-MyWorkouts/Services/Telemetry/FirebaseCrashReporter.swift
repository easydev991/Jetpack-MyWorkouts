import FirebaseCrashlytics
import SharedKit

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
