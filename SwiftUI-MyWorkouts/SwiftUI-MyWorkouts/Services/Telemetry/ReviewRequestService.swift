import Foundation
import Observation

/// Флаг «запрос оценки поставлен в очередь» (паттерн ReviewService
/// SwiftUI-Days): лаунчер [StoreReviewFlowLauncher] выставляет флаг вместо
/// прямого вызова SKStoreReviewController (deprecated с iOS 18), фактический
/// показ системной формы выполняет view-модификатор
/// `.reviewRequestHandling()` на корне через `@Environment(\.requestReview)`
/// (iOS 16+). Наблюдаемое состояние — сессионное, не персистится.
@Observable
final class ReviewRequestService {
    /// Запрос поставлен в очередь: модификатор подхватит смену значения
    /// через `.task(id:)` и вызовет системный запрос оценки.
    private(set) var pendingReviewRequest = false

    /// Ставит запрос в очередь (вызывается лаунчером review-флоу).
    func requestReview() {
        pendingReviewRequest = true
    }

    /// Сбрасывает флаг после фактического запроса (вызывается
    /// view-модификатором; паритет markReviewRequested Днейсов).
    func markReviewRequested() {
        pendingReviewRequest = false
    }
}
