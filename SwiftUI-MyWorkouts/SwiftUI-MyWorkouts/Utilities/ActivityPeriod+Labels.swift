import SharedKit

// MARK: - Ключи названий периодов (паритет DomainEnumLabels.kt)

extension ActivityPeriod {
    /// Ключ названия периода хитмапа.
    var labelKey: String {
        switch self {
        case .month: "overview_period_month"
        case .quarter: "overview_period_quarter"
        case .halfyear: "overview_period_halfyear"
        default: "overview_period_year"
        }
    }
}
