import SharedKit

/// Recording-репортер сбоев (паритет FakeCrashReporter Android-теста):
/// журнал вместо Crashlytics.
final class RecordingCrashReporter: CrashReporter {
    private(set) var logged: [KotlinThrowable] = []

    func logException(throwable: KotlinThrowable, message _: String?) {
        logged.append(throwable)
    }
}
