import SwiftUI

/// Строка легенды статистики: значение уже готовым текстом
/// (паритет StatsLegendRow).
struct StatsLegendRow {
    let label: String
    let valueText: String
    let color: Color
    /// Имя категории для drill-down; `nil` у строк упражнений (некликабельны).
    let category: String?
}
