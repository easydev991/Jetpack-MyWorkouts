import SharedKit

/// Recording-репортер сбоев: журнал вместо Crashlytics.
@MainActor
final class RecordingCountersCrashReporter: CrashReporter {
    private(set) var logged: [KotlinThrowable] = []

    func logException(throwable: KotlinThrowable, message _: String?) {
        logged.append(throwable)
    }
}
