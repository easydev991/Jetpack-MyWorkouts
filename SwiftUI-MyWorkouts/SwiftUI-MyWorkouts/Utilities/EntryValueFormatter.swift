import Foundation

/// Форматтеры значений записи (паритет `EntryValueFormatter.kt`): чистые
/// функции без состояния — разделители/тексты передаются аргументами.
enum EntryValueFormatter {
    /// Значение строки списка (паритет `formatEntryValue`): при нескольких
    /// подходах — «подходы × значение», при одном — только значение.
    static func formatEntryValue(sets: Int32, value: String, separator: String) -> String {
        if sets > 1 {
            return "\(sets)\(separator)\(value)"
        }
        return value
    }

    /// Значение карточки деталей (паритет `formatEntryDetailsValue`): базовый
    /// «подходы × значение» плюс опциональный суффикс веса через пробел.
    static func formatEntryDetailsValue(
        sets: Int32,
        value: String,
        separator: String,
        weightSuffix: String?
    ) -> String {
        let base = formatEntryValue(sets: sets, value: value, separator: separator)
        guard let weightSuffix else { return base }
        return "\(base) \(weightSuffix)"
    }

    /// Доп. вес для отображения (паритет `formatWeightKg`): целые килограммы —
    /// без дробной части («5», не «5.0»), дробные — как введены («2.5»).
    static func formatWeightKg(_ weightKg: Double) -> String {
        let text = String(weightKg)
        if text.hasSuffix(".0") {
            return String(text.dropLast(2))
        }
        return text
    }

    /// Дата/время записи для карточки деталей (паритет `formatDetailDateTime`):
    /// паттерн `d MMMM yyyy, HH:mm` с локалью/зоной из аргументов.
    static func formatDetailDateTime(
        _ dateMillis: Int64,
        locale: Locale = .current,
        timeZone: Foundation.TimeZone = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = "d MMMM yyyy, HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: Double(dateMillis) / 1000))
    }
}
