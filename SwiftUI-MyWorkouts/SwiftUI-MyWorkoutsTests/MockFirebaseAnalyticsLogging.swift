@testable import SwiftUI_MyWorkouts

/// Мок seam-логгера Firebase Analytics: фиксирует последнее событие.
@MainActor
final class MockFirebaseAnalyticsLogging: FirebaseAnalyticsLogging {
    private(set) var eventName: String?
    private(set) var parameters: [String: String]?

    func logEvent(_ name: String, parameters: [String: String]?) {
        eventName = name
        self.parameters = parameters
    }
}
