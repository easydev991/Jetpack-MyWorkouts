import SharedKit

// MARK: - Ключи названий периодов статистики (паритет DomainEnumLabels.kt)

extension StatsPeriod {
    /// Ключ названия периода «Статистики».
    var labelKey: String {
        switch self {
        case .day: "overview_period_day"
        case .week: "overview_period_week"
        case .month: "overview_period_month"
        default: "overview_period_year"
        }
    }
}
