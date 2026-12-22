@testable import SwiftUI_MyWorkouts

/// Recording-провайдер аналитики: журнал событий вместо Firebase.
@MainActor
final class RecordingReviewAnalytics: AnalyticsProvider {
    private(set) var events: [AnalyticsEvent] = []

    func log(event: AnalyticsEvent) {
        events.append(event)
    }
}
