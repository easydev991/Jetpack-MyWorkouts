import SharedKit

// MARK: - Ключи названий вкладок (паритет DomainEnumLabels.kt)

extension OverviewTab {
    /// Ключ названия вкладки обзора (общий для пикеров настроек и хаба;
    /// раньше дублировался fileprivate-копиями в OverviewScreen и
    /// OverviewSettingsScreen).
    var labelKey: String {
        switch self {
        case .stats: "overview_tab_stats"
        case .records: "overview_tab_records"
        default: "overview_tab_activity"
        }
    }
}
