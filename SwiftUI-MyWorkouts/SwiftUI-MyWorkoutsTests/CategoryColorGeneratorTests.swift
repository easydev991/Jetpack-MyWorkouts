import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Тесты порта `CategoryColorGenerator` (tasks.md 5.1 — порт из `:app` в Swift,
/// решение зафиксировано в tasks.md): hue-кольцо pickCategoryHue с injectable
/// случайностью и упаковка HSV→ARGB без android.graphics.Color (паритет
/// `CategoryColorGeneratorTest.kt`).
struct CategoryColorGeneratorTests {
    /// Константный источник случайности — детерминизм теста.
    private func constantRandom(_ value: Double) -> () -> Double {
        { value }
    }

    /// Пустой список — hue напрямую из injectable случайности (паритет
    /// pickCategoryHue ветки empty).
    @Test("Пустой список hue — значение из injectable случайности")
    func emptyExistingHuesReturnsRandomHue() {
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: [], random: constantRandom(0.5))
        #expect(hue == 180, "random() = 0.5 → 0.5 × 360 = 180")
    }

    /// Один существующий hue — случай внутри центрального участка зазора,
    /// отступ ≥ 15° от соседа (паритет largest gap-ветки).
    @Test("Один существующий hue — hue внутри наибольшего зазора с отступом 15°")
    func singleExistingHuePicksInsideLargestGap() {
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: [120], random: constantRandom(0.5))
        #expect(hue == 300, "Зазор [120, 480) = 360°: 120 + 15 + 0.5 × (360 − 30) = 300")
    }

    /// Два существующих hue — первый максимальный зазор (строгое «больше»
    /// в обходе, паритет tie-break Kotlin).
    @Test("Два существующих hue — первый максимальный зазор")
    func twoExistingHuesPickFirstLargestGap() {
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: [0, 180], random: constantRandom(0.5))
        #expect(hue == 90, "Зазоры равны (180°), первый побеждает: 0 + 15 + 0.5 × 150 = 90")
    }

    /// Граница гарантии: наибольший зазор ровно 30° = 2 × 15° — случайная
    /// ширина нулевая, hue в центре зазора (паритет условия ≥ 2 × MIN_HUE_OFFSET).
    @Test("Зазор ровно 30° — hue в центре зазора при любом random")
    func thirtyDegreeGapPicksCenterRegardlessOfRandom() {
        let evenlyTwelve = (0 ..< 12).map { Double($0) * 30 }
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: evenlyTwelve, random: constantRandom(0.9))
        #expect(hue == 15, "Первый зазор [0, 30): 0 + 15 + 0.9 × 0 = 15")
    }

    /// Все зазоры меньше 30° — центр наибольшего зазора без случайности
    /// (паритет center-ветки; повторы допустимы).
    @Test("Все зазоры меньше 30° — центр наибольшего зазора")
    func smallGapsPickCenterOfLargestGap() {
        // 30 hue через 12° (паритет входа Android-теста: целые градусы —
        // зазоры равны точно и tie-break «первый максимальный» устойчив
        // к float-шуму делимого 360/13)
        let evenlySpacedThirty = (0 ..< 30).map { Double($0) * 12 }
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: evenlySpacedThirty, random: constantRandom(0.5))
        #expect(hue == 6, "Все зазоры 12° — центр первого (наибольшего) зазора")
    }

    /// Извлечение hue — порт android.graphics.Color.colorToHSV: базовые цвета.
    @Test("argbToHue извлекает hue базовых цветов (красный 0, зелёный 120, синий 240)")
    func argbToHueExtractsPrimaryHues() {
        #expect(CategoryColorGenerator.argbToHue(argb: Int32(bitPattern: 0xFFFF_0000)) == 0, "Красный — hue 0")
        #expect(CategoryColorGenerator.argbToHue(argb: Int32(bitPattern: 0xFF00_FF00)) == 120, "Зелёный — hue 120")
        #expect(CategoryColorGenerator.argbToHue(argb: Int32(bitPattern: 0xFF00_00FF)) == 240, "Синий — hue 240")
    }

    /// Упаковка HSV→ARGB — порт android.graphics.Color.HSVToColor: hue 180,
    /// фиксированные S/V 0.55 → alpha 0xFF и компоненты p/q/v.
    @Test("hsvToArgb упаковывает hue 180 с фиксированными S/V в непрозрачный ARGB")
    func hsvToArgbPacksHsvIntoOpaqueArgb() {
        let color = CategoryColorGenerator.hsvToArgb(h: 180, s: 0.55, v: 0.55)
        let bits = UInt32(bitPattern: color)
        #expect((bits >> 24) & 0xFF == 0xFF, "Alpha непрозрачный (0xFF)")
        #expect((bits >> 16) & 0xFF == 63, "Красная компонента p = v × (1 − s)")
        #expect((bits >> 8) & 0xFF == 140, "Зелёная компонента v")
        #expect(bits & 0xFF == 140, "Синяя компонента v")
    }

    /// Сквозной сценарий генерации: цвет стандартной PUSH (hue 0) — вход
    /// hue-кольца, новый hue с отступом 15°, результат упакован с alpha 0xFF.
    /// Обратное извлечение hue — с допуском: 8-битная квантизация компонент
    /// ARGB даёт погрешность до ~1°.
    @Test("generateCategoryColor учитывает hue существующих цветов и упаковывает результат")
    func generateCategoryColorUsesExistingHuesAndPacksArgb() {
        let pushRed = Int32(bitPattern: 0xFFFF_5252)
        let color = CategoryColorGenerator.generateCategoryColor(existingColors: [pushRed], random: constantRandom(0.0))

        #expect(
            abs(CategoryColorGenerator.argbToHue(argb: color) - 15) < 1,
            "Красный (hue 0) → 0 + 15 + 0 × (360 − 30), допуск квантизации < 1°"
        )
        #expect((UInt32(bitPattern: color) >> 24) & 0xFF == 0xFF, "Alpha непрозрачный")
    }
}
