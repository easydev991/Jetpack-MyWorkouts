import FirebaseCrashlytics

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
