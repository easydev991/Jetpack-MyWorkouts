import Foundation
import SharedKit

// MARK: - Группировка записей по дням (паритет EntryDateGrouper.kt)

/// Секция списка записей главного экрана: календарная дата (полночь дня в
/// зоне `calendar`) и записи этого дня (паритет `DateSection`).
struct DateSection {
    /// Полночь календарного дня секции в зоне группировки.
    let date: Date

    /// Записи секции, по убыванию `date` (epoch millis).
    var items: [EntryListItem]
}
