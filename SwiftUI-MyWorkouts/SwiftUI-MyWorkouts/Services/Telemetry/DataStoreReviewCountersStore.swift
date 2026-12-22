import Foundation
import SharedKit

/// Производственный мост [ReviewCountersStoring] над Kotlin
/// `ReviewCountersDataStore`: completion-боксы suspend-методов без SKIE,
/// снимок счётчиков — `firstFlowValue` (паритет Kotlin `counters.first()`).
final class DataStoreReviewCountersStore: ReviewCountersStoring {
    private let dataStore: ReviewCountersDataStore

    init(dataStore: ReviewCountersDataStore) {
        self.dataStore = dataStore
    }

    func incrementCreatedEntriesCount() async -> (any Error)? {
        await withCheckedContinuation { continuation in
            dataStore.incrementCreatedEntriesCount { continuation.resume(returning: $0) }
        }
    }

    func readCountersSnapshot() async -> ReviewCounters? {
        let value = await FlowCollectors.firstFlowValue(of: dataStore.counters)
        return value as? ReviewCounters
    }

    func markMilestonePassed(milestone: Int32) async -> (any Error)? {
        await withCheckedContinuation { continuation in
            dataStore.markMilestonePassed(milestone: milestone) {
                continuation.resume(returning: $0)
            }
        }
    }
}
