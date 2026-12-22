import Foundation
import SharedKit

/// Swift-seam над хранилищем счётчиков review-майлстоунов: производственная
/// реализация — [DataStoreReviewCountersStore] (мост к Kotlin
/// `ReviewCountersDataStore`), тесты — in-memory фейк (Kotlin-класс
/// не мокается: финальный, DataStore-фикстуры из Swift не собираются —
/// PreferenceDataStoreFactory не экспортирована). Сигнатуры async с
/// `Error?` — паритет completion-мостов без SKIE.
protocol ReviewCountersStoring: AnyObject {
    /// Атомарный инкремент счётчика созданных записей.
    func incrementCreatedEntriesCount() async -> (any Error)?

    /// Одноразовый снимок счётчиков; `nil` — сбой чтения.
    func readCountersSnapshot() async -> ReviewCounters?

    /// Отметка майлстоуна пройденным (атомарно со снятием совпадающего pending).
    func markMilestonePassed(milestone: Int32) async -> (any Error)?
}
