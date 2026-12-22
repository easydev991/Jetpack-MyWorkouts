import Foundation
@testable import SwiftUI_MyWorkouts

/// Гейт-двойник сброса счётчиков review (паритет CompletableDeferred-гейта
/// deleteAllData в фейковом репозитории): reset паркует завершение до
/// ручного релиза из теста — тест управляет моментом «сброс завершился» и
/// проверяет порядок «сброс завершён → публикация deleted». Состояние под
/// NSLock: reset() исполняется вне MainActor (nonisolated async), а тест
/// читает флаги и релизит с MainActor.
final class GatedReviewCountersResetter: ReviewCountersResetting {
    private let lock = NSLock()
    private var parkedCompletion: (((any Error)?) -> Void)?
    private var resetCalled = false

    /// Признак «reset запрошен VM» (до завершения).
    var isResetCalled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return resetCalled
    }

    func reset() async -> (any Error)? {
        lock.lock()
        resetCalled = true
        lock.unlock()
        return await withCheckedContinuation { continuation in
            lock.lock()
            parkedCompletion = { error in
                continuation.resume(returning: error)
            }
            lock.unlock()
        }
    }

    /// Завершает припаркованный сброс (ровно один раз) с исходом `error`.
    func release(_ error: (any Error)? = nil) {
        lock.lock()
        let parked = parkedCompletion
        parkedCompletion = nil
        lock.unlock()
        parked?(error)
    }
}
