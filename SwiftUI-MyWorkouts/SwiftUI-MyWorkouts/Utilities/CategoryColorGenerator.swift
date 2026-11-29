import Foundation

// Порт app/src/main/java/com/myworkouts/data/repository/CategoryColorGenerator.kt
// (tasks.md 5.1, решение зафиксировано: для iOS портируется в Swift, т.к.
// генератор использует android.graphics.Color). Hue-извлечение (colorToHSV)
// и упаковка HSV→ARGB (HSVToColor) портированы по алгоритму AOSP
// Color.java; функции чистые, детерминизм — через injectable случайность.

/// Генератор цветов категорий (namespace со static-функциями, паритет
/// DurationFormatter): hue-кольцо, HSV↔ARGB по алгоритму AOSP Color.java.
enum CategoryColorGenerator {
    /// Полное кольцо hue в модели HSV (custom-categories, design Decision 3).
    private static let degreesInHueRing: Double = 360

    /// Минимальный угловой отступ hue новой категории от существующих
    /// (custom-categories, design Decision 3): гарантирован, пока наибольший
    /// зазор кольца не меньше 2 × minHueOffset (30°).
    private static let minHueOffset: Double = 15

    /// Фиксированные насыщенность/яркость — визуально согласованы с палитрой
    /// категорий (паритет CATEGORY_COLOR_SATURATION/VALUE).
    private static let categoryColorSaturation = 0.55
    private static let categoryColorValue = 0.55

    /// Положительный остаток от деления на 360° (паритет Kotlin `Float.mod`).
    private static func modHueRing(_ value: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: degreesInHueRing)
        return remainder < 0 ? remainder + degreesInHueRing : remainder
    }

    /// Выбирает hue для новой категории на hue-кольце (custom-categories,
    /// design Decision 3) — чистая функция, детерминизм через injectable
    /// `random` (равномерное значение в [0, 1)).
    ///
    /// Наибольший зазор кольца `gap ≥ 2 × minHueOffset` (30°) — случайный hue
    /// внутри центрального участка зазора, до обоих соседних hue остаётся ≥ 15°;
    /// все зазоры меньше 30° — центр наибольшего зазора (отступ может
    /// нарушаться — повторы допустимы). Гарантия отступа держит до 12
    /// категорий: максимальный зазор ≥ среднего 360/n ≥ 30°.
    ///
    /// - Parameters:
    ///   - existingHues: hue существующих категорий (активных и архивных)
    ///   - random: injectable источник случайности
    /// - Returns: hue новой категории в градусах
    static func pickCategoryHue(existingHues: [Double], random: () -> Double) -> Double {
        if existingHues.isEmpty {
            return random() * degreesInHueRing
        }
        let sortedHues = existingHues.map { modHueRing($0) }.sorted()
        var largestGap = -1.0
        var gapStart = 0.0
        for (index, start) in sortedHues.enumerated() {
            let end = index == sortedHues.count - 1
                ? sortedHues[0] + degreesInHueRing
                : sortedHues[index + 1]
            let gap = end - start
            if gap > largestGap {
                largestGap = gap
                gapStart = start
            }
        }
        return largestGap >= 2 * minHueOffset
            ? gapStart + minHueOffset + random() * (largestGap - 2 * minHueOffset)
            : gapStart + largestGap / 2
    }

    /// Извлекает hue из ARGB-цвета — порт `android.graphics.Color.colorToHSV`
    /// (AOSP Color.java: max == min → 0; красный сектор по модулю 6; h < 0 →
    /// +360). Единая модель HSV во всех расчётах (паритет colorToHSV).
    static func argbToHue(argb: Int32) -> Double {
        let bits = UInt32(bitPattern: argb)
        let r = Double((bits >> 16) & 0xFF) / 255
        let g = Double((bits >> 8) & 0xFF) / 255
        let b = Double(bits & 0xFF) / 255
        let maxComponent = max(r, g, b)
        let minComponent = min(r, g, b)
        let deltaMaxMin = maxComponent - minComponent
        var h = 0.0
        if maxComponent != minComponent {
            if maxComponent == r {
                h = ((g - b) / deltaMaxMin).truncatingRemainder(dividingBy: 6) * 60
            } else if maxComponent == g {
                h = ((b - r) / deltaMaxMin + 2) * 60
            } else {
                h = ((r - g) / deltaMaxMin + 4) * 60
            }
            if h < 0 {
                h += degreesInHueRing
            }
        }
        return h
    }

    /// Упаковка HSV → ARGB (alpha 0xFF) — порт `android.graphics.Color.HSVToColor`
    /// (AOSP Color.java: сектор hue/60, p/q/t, компоненты `int(x × 255 + 0.5)`).
    static func hsvToArgb(h: Double, s: Double, v: Double) -> Int32 {
        let sector = h / 60
        let sectorIndex = Int(sector) % 6
        let sectorFraction = sector - Double(Int(sector))
        let p = v * (1 - s)
        let q = v * (1 - s * sectorFraction)
        let t = v * (1 - s * (1 - sectorFraction))
        let (r, g, b): (Double, Double, Double)
        switch sectorIndex {
        case 1: (r, g, b) = (q, v, p)
        case 2: (r, g, b) = (p, v, t)
        case 3: (r, g, b) = (p, q, v)
        case 4: (r, g, b) = (t, p, v)
        case 5: (r, g, b) = (v, p, q)
        default: (r, g, b) = (v, t, p)
        }
        let red = UInt32(r * 255 + 0.5)
        let green = UInt32(g * 255 + 0.5)
        let blue = UInt32(b * 255 + 0.5)
        return Int32(bitPattern: (0xFF << 24) | (red << 16) | (green << 8) | blue)
    }

    /// Генерирует ARGB-цвет категории по правилам custom-categories (design
    /// Decision 3 архивного change `custom-categories`): существующие цвета →
    /// hue через argbToHue (единая модель HSV во всех расчётах), hue —
    /// pickCategoryHue, S/V фиксированные. Инжектится в CategoryCreateViewModel
    /// как генератор цвета пикера (custom-categories-color-change, design
    /// Decision 1); операции создания цвет не генерируют.
    ///
    /// - Parameters:
    ///   - existingColors: ARGB-цвета существующих категорий
    ///   - random: injectable источник случайности
    /// - Returns: ARGB-цвет новой категории
    static func generateCategoryColor(existingColors: [Int32], random: () -> Double) -> Int32 {
        let hues = existingColors.map { argbToHue(argb: $0) }
        let hue = pickCategoryHue(existingHues: hues, random: random)
        return hsvToArgb(h: hue, s: categoryColorSaturation, v: categoryColorValue)
    }
}
