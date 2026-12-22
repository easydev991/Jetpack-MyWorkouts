import Foundation
import SharedKit

/// Swift-реализация порта `ReviewFlowLauncher` (tasks.md 3.3, design D2):
/// ставит флаг запроса в [ReviewRequestService] — фактический показ
/// системной формы выполняет view-модификатор `.reviewRequestHandling()`
/// на корне через `@Environment(\.requestReview)`. Исход запуска — всегда
/// Shown: SDK не сообщает ни показ, ни сбои, классифицировать нечего
/// (паритет github-ветки flavor-реализаций Android); на момент
/// completionHandler'а запрос поставлен в очередь, но ещё не показан —
/// исход обесценивается сознательно (решение владельца, паритет Днейсов).
final class StoreReviewFlowLauncher: ReviewFlowLauncher {
    private let service: ReviewRequestService

    init(service: ReviewRequestService) {
        self.service = service
    }

    func launch(completionHandler: @escaping (ReviewFlowOutcome?, Error?) -> Void) {
        service.requestReview()
        completionHandler(ReviewFlowOutcomeShown.shared, nil)
    }
}
