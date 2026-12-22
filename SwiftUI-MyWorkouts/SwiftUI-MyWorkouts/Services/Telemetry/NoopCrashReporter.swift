import SharedKit

/// Noop-реализация порта телеметрии сбоев для debug-сборки (tasks.md 3.3,
/// паритет BuildConfig.DEBUG-выбора в MainActivity.kt).
final class NoopCrashReporter: CrashReporter {
    func logException(throwable _: KotlinThrowable, message _: String?) {}
}
