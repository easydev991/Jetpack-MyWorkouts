package com.myworkouts.data.db

import platform.Foundation.NSLocale
import platform.Foundation.preferredLanguages

/**
 * Словари «ключ шаблона → название» (design D4): строковые ресурсы `:app`
 * на iOS недоступны, поэтому каталог локализуется словарями. Названия —
 * паритет `app/src/main/res/{values,values-en}/strings.xml`.
 */
private val enNames: Map<String, String> =
    mapOf(
        "exercise_pullups" to "Pull-ups",
        "exercise_australian_pullups" to "Australian pull-ups",
        "exercise_squats" to "Squats",
        "exercise_pushups" to "Push-ups",
        "exercise_pushups_knees" to "Knee push-ups",
        "exercise_lunges" to "Lunges",
        "exercise_bars" to "Bar dips",
        "exercise_plank" to "Plank",
        "exercise_crunches" to "Crunches",
        "exercise_hanging_leg_raises" to "Hanging leg raises",
        "exercise_pistol_squats" to "Pistol squats",
        "exercise_running" to "Running",
        "exercise_jump_rope" to "Jump rope"
    )

private val ruNames: Map<String, String> =
    mapOf(
        "exercise_pullups" to "Подтягивания",
        "exercise_australian_pullups" to "Австралийские подтягивания",
        "exercise_squats" to "Приседания",
        "exercise_pushups" to "Отжимания",
        "exercise_pushups_knees" to "Отжимания на коленях",
        "exercise_lunges" to "Выпады",
        "exercise_bars" to "Отжимания на брусьях",
        "exercise_plank" to "Планка",
        "exercise_crunches" to "Скручивания",
        "exercise_hanging_leg_raises" to "Подъёмы ног в висе",
        "exercise_pistol_squats" to "Приседания пистолетиком",
        "exercise_running" to "Бег",
        "exercise_jump_rope" to "Скакалка"
    )

/**
 * ru-устройство ли (решение владельца 19.11): ru-имена — только на
 * ru-устройствах, все остальные локали получают en (паритет фолбэку
 * UI-строк: String Catalog с dev-языком en; эталон Days — тот же
 * en-фолбэк UI). Осознанное отличие от Android-ресурсов: там дефолтные
 * `values/` — ru, не-ru/en устройство получает ru.
 * `NSLocale.preferredLanguages` отражает и пер-апп локаль
 * (AppleLanguages), которой управляет локаль-механика скриншот-лейна
 * и пользовательские настройки языка приложения.
 */
private fun isRuLocale(): Boolean =
    (NSLocale.preferredLanguages.firstOrNull() as? String)?.startsWith("ru") == true

/**
 * iOS-резолв шаблона [standardExercisesTemplate] в [StandardExercise]
 * с названием по локали приложения — ru или en (паритет Android:
 * `R.string.exercise_*` при prepopulate). Контракт набора — спецификация
 * словарей: полнота не проверяется рантаймно, отсутствующий ключ падает
 * checkNotNull'ом.
 *
 * @return Список из ровно 13 записей, без дублей
 */
fun standardExercises(): List<StandardExercise> {
    val names = if (isRuLocale()) ruNames else enNames
    return standardExercisesTemplate.map { template ->
        StandardExercise(
            name = checkNotNull(names[template.nameKey]) { "Нет названия для ключа ${template.nameKey}" },
            category = template.category,
            measuredBy = template.measuredBy,
            iconNumber = template.iconNumber
        )
    }
}
