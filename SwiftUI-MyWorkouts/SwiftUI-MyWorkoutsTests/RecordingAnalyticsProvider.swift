@testable import SwiftUI_MyWorkouts

/// Recording-провайдер аналитики для VM-тестов (паритет
/// RecordingAnalyticsProvider Android-тестов): события копятся в списке,
/// реальный SDK не трогается. Internal — используется и другими suites
/// этого таргета (навык swift-testing, проектный: моки — в общих файлах таргета).
final class RecordingAnalyticsProvider: AnalyticsProvider {
    private(set) var events: [AnalyticsEvent] = []

    func log(event: AnalyticsEvent) {
        events.append(event)
    }

    /// Был ли зафиксирован user_action указанного типа.
    func hasUserAction(_ action: AnalyticsEvent.UserActionType) -> Bool {
        events.contains { event in
            if case let .UserAction(logged, _) = event {
                return logged == action
            }
            return false
        }
    }

    /// Был ли зафиксирован app_error с указанной операцией.
    func hasAppError(_ operation: AnalyticsEvent.AppErrorOperation) -> Bool {
        events.contains { event in
            if case let .AppError(logged, _) = event {
                return logged == operation
            }
            return false
        }
    }
}
