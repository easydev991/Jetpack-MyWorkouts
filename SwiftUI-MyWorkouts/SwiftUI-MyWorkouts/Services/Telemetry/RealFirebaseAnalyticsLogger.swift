import FirebaseAnalytics

/// Реальная обёртка Firebase Analytics (release): на тесты не ходит,
/// паритет примечания «на JVM не тестируется» в FirebaseAnalyticsProvider.kt.
final class RealFirebaseAnalyticsLogger: FirebaseAnalyticsLogging {
    func logEvent(_ name: String, parameters: [String: String]?) {
        Analytics.logEvent(name, parameters: parameters)
    }
}
