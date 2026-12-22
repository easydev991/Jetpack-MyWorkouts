import SharedKit

/// Fake лаунчера review-флоу: считает запуски вместо постановки флага в
/// ReviewRequestService (показ системной формы — view-модификатор на корне).
@MainActor
final class FakeReviewLauncher: ReviewFlowLauncher {
    private(set) var launchCount = 0

    func launch(completionHandler: @escaping (ReviewFlowOutcome?, Error?) -> Void) {
        launchCount += 1
        completionHandler(ReviewFlowOutcomeShown.shared, nil)
    }
}
