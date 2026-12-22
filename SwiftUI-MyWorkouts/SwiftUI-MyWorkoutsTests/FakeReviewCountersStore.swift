import SharedKit
@testable import SwiftUI_MyWorkouts

/// In-memory хранилище счётчиков review-майлстоунов (фейк
/// ReviewCountersStoring): инкремент и отметка пройденным считаются,
/// снимок собирается из счётчика и сидов пройденных/pending.
@MainActor
final class FakeReviewCountersStore: ReviewCountersStoring {
    private(set) var incrementCount = 0
    private(set) var markPassedCount = 0

    /// Сид пройденных майлстоунов: сохранение поверх них может не
    /// достигать нового порога.
    var passedSeed: Set<KotlinInt> = []

    /// Сид pending: непустой блокирует решение декайдера (паритет
    /// guard в ReviewMilestoneDecider).
    var pendingSeed: KotlinInt?

    func incrementCreatedEntriesCount() async -> (any Error)? {
        incrementCount += 1
        return nil
    }

    func readCountersSnapshot() async -> ReviewCounters? {
        ReviewCounters(
            createdEntriesCount: Int32(incrementCount),
            passedMilestones: passedSeed,
            pendingMilestone: pendingSeed
        )
    }

    func markMilestonePassed(milestone _: Int32) async -> (any Error)? {
        markPassedCount += 1
        return nil
    }
}
