/// Seam над Crashlytics для тестов FirebaseCrashReporter (контракт
/// пакетов 1↔2, tasks.md 3.2): setCustomKey + запись ошибки.
protocol CrashlyticsRecording {
    func setCustomValue(_ value: String, forKey key: String)
    func record(_ error: Error)
}
