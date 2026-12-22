import SharedKit
import SwiftUI
import UIKit

// MARK: - Чистые хелперы страницы «Статистики» (паритет StatsScreen.kt)

/// Чистые хелперы «Статистики»: состояние страницы окна, донат и легенда.
enum StatsCharts {
    /// Максимальное смещение листалки (add-stats-period-pager, design D2):
    /// максимум ключей карты агрегатов (ключи 0..maxOffset без дыр); пустая
    /// карта — 0, единственное актуальное окно.
    static func maxStatsOffset(_ state: StatsUiState) -> Int {
        state.statsByOffset.keys.max() ?? 0
    }

    /// Агрегаты окна [offset] из карты: отсутствующий ключ и пустая карта —
    /// пустая страница (паритет statsOf, чтение без force-unwrap).
    static func statsOf(_ state: StatsUiState, offset: Int) -> CategoryStatsResult {
        state.statsByOffset[offset]
            ?? CategoryStatsResult(categoryTotals: [], exerciseTotals: [:], drillGroups: [:])
    }

    /// Цвет категории из модели (`colorArgb`); отсутствующее в каталоге
    /// имя — нейтральный цвет темы (паритет categoryColor StatsScreen.kt).
    /// ARGB → Color — общий `Color(argb:)` (Utilities/Color+ARGB.swift).
    static func categoryColor(name: String, colors: [String: Int32], neutral: Color) -> Color {
        guard let argb = colors[name] else { return neutral }
        return Color(argb: argb)
    }

    /// Процент строки легенды от базы её уровня — расчёт в ядре (percentOf),
    /// формат — FormatStyle percent по локали (ru «N %», en «N%»);
    /// локал-зависимый формат процента строковым ресурсом не выражается
    /// (варнинг Xcode).
    static func percentText(totalSets: Int32, baseSets: Int32) -> String {
        let percent = ComputeCategoryStatsKt.percentOf(totalSets: totalSets, baseSets: baseSets)
        return Int(percent).formatted(.percent)
    }

    /// Секторы доната: обзор — по категориям (цвет `colorArgb` из модели),
    /// drill-down — по упражнениям (оттенки цвета категории). Доля — по
    /// сумме подходов (паритет donutSlices).
    static func donutSlices(
        _ page: CategoryStatsResult,
        _ selected: String?,
        colors: [String: Int32],
        neutral: Color
    ) -> [DonutChartView.Slice] {
        if selected == nil {
            return page.categoryTotals.map { total in
                DonutChartView.Slice(
                    color: categoryColor(name: total.category, colors: colors, neutral: neutral),
                    sets: total.totalSets
                )
            }
        }
        let drillBase = categoryColor(name: selected ?? "", colors: colors, neutral: neutral)
        return (page.exerciseTotals[selected ?? ""] ?? []).enumerated().map { index, total in
            DonutChartView.Slice(
                color: shade(drillBase, deltaL: shadeDelta(index: index)),
                sets: total.totalSets
            )
        }
    }

    /// Строки легенды: категории (кликабельны) или упражнения drill-down.
    /// Значение — процент от суммы подходов отображаемых строк уровня
    /// (паритет legendItems).
    static func legendItems(
        _ page: CategoryStatsResult,
        _ selected: String?,
        colors: [String: Int32],
        neutral: Color
    ) -> [StatsLegendRow] {
        if selected == nil {
            let base = page.categoryTotals.reduce(Int32(0)) { $0 + $1.totalSets }
            return page.categoryTotals.map { total in
                StatsLegendRow(
                    label: CategoryLabels.categoryLabel(total.category),
                    valueText: percentText(totalSets: total.totalSets, baseSets: base),
                    color: categoryColor(name: total.category, colors: colors, neutral: neutral),
                    category: total.category
                )
            }
        }
        let totals = page.exerciseTotals[selected ?? ""] ?? []
        let base = totals.reduce(Int32(0)) { $0 + $1.totalSets }
        let drillBase = categoryColor(name: selected ?? "", colors: colors, neutral: neutral)
        return totals.enumerated().map { index, total in
            StatsLegendRow(
                label: total.exerciseName,
                valueText: percentText(totalSets: total.totalSets, baseSets: base),
                color: shade(drillBase, deltaL: shadeDelta(index: index)),
                category: nil
            )
        }
    }

    /// Дельты светлоты долей упражнений: чередуем светлее/темнее для
    /// контраста соседних долей (паритет shadeDeltas макета).
    private static let shadeDeltas: [Int] = [0, 32, -28, 45, -40]

    private static func shadeDelta(index: Int) -> Int {
        shadeDeltas[min(index, shadeDeltas.count - 1)]
    }

    /// Оттенок цвета категории: сдвиг светлоты в HSL, hue и saturation
    /// сохраняются (паритет shade StatsScreen.kt — ColorUtils.colorToHSL /
    /// HSLToColor).
    private static func shade(_ color: Color, deltaL: Int) -> Color {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let maxComponent = max(red, green, blue)
        let minComponent = min(red, green, blue)
        let luminance = (maxComponent + minComponent) / 2
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        if maxComponent != minComponent {
            let delta = maxComponent - minComponent
            saturation = delta / (1 - abs(2 * luminance - 1))
            if maxComponent == red {
                hue = (green - blue) / delta
            } else if maxComponent == green {
                hue = (blue - red) / delta + 2
            } else {
                hue = (red - green) / delta + 4
            }
            hue = (hue * 60).truncatingRemainder(dividingBy: 360)
            if hue < 0 {
                hue += 360
            }
        }
        let shifted = min(max(luminance + CGFloat(deltaL) / 100, 0.08), 0.92)
        let rgb = hslToRgb(hue: hue, saturation: saturation, luminance: shifted)
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    /// HSL → RGB (компоненты 0...1).
    private static func hslToRgb(hue: CGFloat, saturation: CGFloat, luminance: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        if saturation == 0 {
            return (luminance, luminance, luminance)
        }
        let chroma = (1 - abs(2 * luminance - 1)) * saturation
        let hueSector = hue / 60
        let secondary = chroma * (1 - abs(hueSector.truncatingRemainder(dividingBy: 2) - 1))
        var (red, green, blue): (CGFloat, CGFloat, CGFloat)
        switch Int(hueSector) % 6 {
        case 0: (red, green, blue) = (chroma, secondary, 0)
        case 1: (red, green, blue) = (secondary, chroma, 0)
        case 2: (red, green, blue) = (0, chroma, secondary)
        case 3: (red, green, blue) = (0, secondary, chroma)
        case 4: (red, green, blue) = (secondary, 0, chroma)
        default: (red, green, blue) = (chroma, 0, secondary)
        }
        let offset = luminance - chroma / 2
        return (red + offset, green + offset, blue + offset)
    }
}
