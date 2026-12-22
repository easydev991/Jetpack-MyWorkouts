import Foundation
import SharedKit

/// Производственный мост [ReviewCountersResetting] над Kotlin
/// `ReviewCountersDataStore.reset()`: completion-бокс suspend-вызова
/// без SKIE.
final class DataStoreReviewCountersResetter: ReviewCountersResetting {
    private let dataStore: ReviewCountersDataStore

    init(dataStore: ReviewCountersDataStore) {
        self.dataStore = dataStore
    }

    func reset() async -> (any Error)? {
        await withCheckedContinuation { continuation in
            dataStore.reset { continuation.resume(returning: $0) }
        }
    }
}
