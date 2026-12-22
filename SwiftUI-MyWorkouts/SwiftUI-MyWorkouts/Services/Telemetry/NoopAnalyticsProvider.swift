import SharedKit

/// Noop-провайдер для debug и тестовых окружений (паритет
/// NoopAnalyticsProvider.kt): не выполняет никаких действий при
/// логировании событий.
final class NoopAnalyticsProvider: AnalyticsProvider {
    func log(event _: AnalyticsEvent) {}
}
