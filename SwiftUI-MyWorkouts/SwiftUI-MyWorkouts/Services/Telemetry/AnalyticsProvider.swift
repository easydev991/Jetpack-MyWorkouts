/// Точка поставки событий аналитики (паритет
/// app/src/main/java/com/myworkouts/analytics/AnalyticsProvider.kt).
/// Реализации: Firebase (release) и Noop (debug/тесты) — выбор в
/// AppDependencies по `#if DEBUG` (паритет BuildConfig.DEBUG в
/// MainActivity.kt); в VM инъекция параметром для перехвата в тестах.
protocol AnalyticsProvider {
    /// Логирует событие аналитики.
    func log(event: AnalyticsEvent)
}
