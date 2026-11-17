import StoreKit
import SwiftUI

/// View-модификатор показа отложенного запроса оценки (паттерн
/// SwiftUI-Days, ReviewRequestModifier): следит за флагом
/// [ReviewRequestService.pendingReviewRequest], после смены флага выжидает
/// 0.8 c (запрос уходит уже после смены сцены) и вызывает системный запрос
/// через `@Environment(\.requestReview)`. Подавление для UI-тестов и
/// скриншотов отдельно не дублируется: `-uiTest` гейтится в
/// [ReviewAutoRequestCoordinator] до вызова лаунчера — флаг не выставляется.
private struct ReviewRequestModifier: ViewModifier {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.requestReview) private var requestReview

    func body(content: Content) -> some View {
        content
            .task(id: dependencies.reviewRequestService.pendingReviewRequest) {
                guard dependencies.reviewRequestService.pendingReviewRequest else { return }
                do {
                    try await Task.sleep(for: .seconds(0.8))
                } catch {
                    // Отмена таска (смена флага/исчезновение view) — запрос отменён.
                    return
                }
                guard dependencies.reviewRequestService.pendingReviewRequest else { return }
                requestReview()
                dependencies.reviewRequestService.markReviewRequested()
            }
    }
}

extension View {
    /// Подключает показ отложенного запроса оценки (на корне приложения).
    func reviewRequestHandling() -> some View {
        modifier(ReviewRequestModifier())
    }
}
