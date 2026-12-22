import Foundation

// MARK: - Seam сброса счётчиков review

/// Seam сброса счётчиков review-майлстоунов для AppDataViewModel (по
/// образцу `ReviewCountersStoring`): производственная реализация —
/// [DataStoreReviewCountersResetter] (мост к Kotlin
/// `ReviewCountersDataStore`), тесты — гейт-двойник с управляемым
/// завершением (Kotlin-класс не мокается: финальный, DataStore-фикстуры
/// из Swift не собираются — `PreferenceDataStoreFactory` не
/// экспортирована). Контракт Android-паритета (AppDataViewModel.kt,
/// onSuccess-ветка `deleteAllData`): `reset()` — suspend-вызов, его
/// завершение предшествует возврату `DELETED`.
protocol ReviewCountersResetting: AnyObject {
    /// Полный сброс счётчиков; ошибка — сбой хранилища (гасится тихим
    /// логом, результат удаления не меняется).
    func reset() async -> (any Error)?
}
