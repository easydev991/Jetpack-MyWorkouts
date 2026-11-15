package com.myworkouts.data.repository

import kotlin.random.Random

// Хелперы остались в :app (move-data 4.1): генерация через
// android.graphics.Color недоступна в commonMain :shared, а репозиторий
// цвет получает из формы готовым — операции создания/обновления его не
// вызывают. Пакет сохранён: потребители (CategoryCreateViewModel,
// CategoryColorGeneratorTest) не меняются.

/** Полное кольцо hue в модели HSV (custom-categories, design Decision 3). */
private const val DEGREES_IN_HUE_RING = 360f

/**
 * Минимальный угловой отступ hue новой категории от существующих
 * (custom-categories, design Decision 3): гарантирован, пока наибольший
 * зазор кольца не меньше `2 × MIN_HUE_OFFSET`.
 */
private const val MIN_HUE_OFFSET = 15f

/** Фиксированные насыщенность/яркость — визуально согласованы с палитрой категорий. */
private const val CATEGORY_COLOR_SATURATION = 0.55f
private const val CATEGORY_COLOR_VALUE = 0.55f

/** Число компонент HSV-массива `android.graphics.Color` (hue, saturation, value). */
private const val HSV_COMPONENTS = 3

/**
 * Выбирает hue для новой категории на hue-кольце (custom-categories,
 * design Decision 3) — чистая функция, детерминизм через injectable
 * [random] для JVM-тестов.
 *
 * Наибольший зазор кольца `gap ≥ 2 × MIN_HUE_OFFSET` (30°) — случайный
 * hue внутри центрального участка зазора, до обоих соседних hue остаётся
 * ≥ 15°; все зазоры меньше 30° — центр наибольшего зазора (отступ может
 * нарушаться — повторы допустимы). Гарантия отступа держит до 12
 * категорий: максимальный зазор ≥ среднего `360/n` ≥ 30°.
 *
 * @param existingHues hue существующих категорий (активных и архивных)
 * @param random injectable источник случайности
 * @return hue новой категории в градусах
 */
internal fun pickCategoryHue(
    existingHues: List<Float>,
    random: Random
): Float {
    if (existingHues.isEmpty()) {
        return random.nextFloat() * DEGREES_IN_HUE_RING
    }
    val sortedHues = existingHues.map { it.mod(DEGREES_IN_HUE_RING) }.sorted()
    var largestGap = -1f
    var gapStart = 0f
    for (index in sortedHues.indices) {
        val start = sortedHues[index]
        val end =
            if (index == sortedHues.lastIndex) {
                sortedHues[0] + DEGREES_IN_HUE_RING
            } else {
                sortedHues[index + 1]
            }
        val gap = end - start
        if (gap > largestGap) {
            largestGap = gap
            gapStart = start
        }
    }
    return if (largestGap >= 2 * MIN_HUE_OFFSET) {
        gapStart + MIN_HUE_OFFSET + random.nextFloat() * (largestGap - 2 * MIN_HUE_OFFSET)
    } else {
        gapStart + largestGap / 2f
    }
}

/**
 * Генерирует ARGB-цвет категории по правилам custom-categories (design
 * Decision 3 архивного change `custom-categories`): существующие цвета →
 * hue через `Color.colorToHSV` (единая модель HSV во всех расчётах),
 * hue — [pickCategoryHue], S/V фиксированные. `internal` — для инжекта
 * в `CategoryCreateViewModel` как генератора цвета пикера
 * (custom-categories-color-change, design Decision 1); операции создания
 * цвет больше не генерируют — `android.graphics.Color` на JVM
 * недоступен, поэтому VM-тесты подменяют генератор lambda-стабом.
 *
 * @param existingColors ARGB-цвета существующих категорий
 * @param random injectable источник случайности
 * @return ARGB-цвет новой категории
 */
internal fun generateCategoryColor(
    existingColors: List<Int>,
    random: Random
): Int {
    val hsv = FloatArray(HSV_COMPONENTS)
    val hues =
        existingColors.map { color ->
            android.graphics.Color.colorToHSV(color, hsv)
            hsv[0]
        }
    val hue = pickCategoryHue(hues, random)
    return android.graphics.Color.HSVToColor(
        floatArrayOf(hue, CATEGORY_COLOR_SATURATION, CATEGORY_COLOR_VALUE)
    )
}
