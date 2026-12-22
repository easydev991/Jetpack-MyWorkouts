import Foundation

/// Seam над Firebase Analytics для тестов FirebaseAnalyticsProvider
/// (контракт пакетов 1↔2, tasks.md 3.2): реальные вызовы SDK изолированы
/// в [RealFirebaseAnalyticsLogger], маппинг событий тестируется против
/// мока этого протокола.
protocol FirebaseAnalyticsLogging {
    func logEvent(_ name: String, parameters: [String: String]?)
}
