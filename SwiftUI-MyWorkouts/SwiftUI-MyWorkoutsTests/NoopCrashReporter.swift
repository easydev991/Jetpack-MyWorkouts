import SharedKit

/// Noop-репортер сбоев для VM-тестов (паритет NoopCrashReporter debug-сборки):
/// логи отбрасываются, реальный Crashlytics не трогается. Internal —
/// используется и другими suites этого таргета (моки — в общих файлах
/// таргета, навык swift-testing, проектный).
final class NoopCrashReporter: CrashReporter {
    func logException(throwable _: KotlinThrowable, message _: String?) {}
}
