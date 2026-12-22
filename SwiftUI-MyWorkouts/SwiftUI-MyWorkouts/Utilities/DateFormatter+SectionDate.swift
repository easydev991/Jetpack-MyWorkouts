import Foundation

// MARK: - Форматтеры заголовков секций (общие экземпляры)

/// Форматтеры переиспользуются заголовками секций/дат на других экранах
/// (DrillEntriesList статистики, строки рекордов) — создание DateFormatter
/// на рендер дорого.
extension DateFormatter {
    /// Формат дат текущего года — паритет `DateTimeFormatter.ofPattern("EEE, d MMM")`
    /// с локалью по умолчанию (без ветвления ru/en).
    static let shortSectionDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, d MMM"
        return formatter
    }()

    /// Формат дат прошлых лет — паритет `DateTimeFormatter.ofPattern("EEE, dd.MM.yyyy")`.
    static let archiveSectionDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, dd.MM.yyyy"
        return formatter
    }()
}
