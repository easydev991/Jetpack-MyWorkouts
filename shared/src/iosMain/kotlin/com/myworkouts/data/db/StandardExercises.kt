package com.myworkouts.data.db

/**
 * Временный en-словарь «ключ шаблона → английское название» (design D4):
 * строковые ресурсы `:app` на iOS недоступны, локализация iOS-ресурсами
 * планируется в iOS-конверте. Названия — из
 * `app/src/main/res/values-en/strings.xml`.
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

/**
 * iOS-резолв шаблона [standardExercisesTemplate] в [StandardExercise]
 * с английскими названиями (design D4). Контракт набора — спецификация
 * словаря: полнота en-словаря на этой фазе рантаймно не проверяется
 * (JVM-тест 1.3 исполняется на android-варианте, iOS-гейты — только
 * компиляция), верификация — на iOS-конверте.
 *
 * @return Список из ровно 13 записей, без дублей
 */
fun standardExercises(): List<StandardExercise> =
    standardExercisesTemplate.map { template ->
        StandardExercise(
            name = checkNotNull(enNames[template.nameKey]) { "Нет en-названия для ключа ${template.nameKey}" },
            category = template.category,
            measuredBy = template.measuredBy,
            iconNumber = template.iconNumber
        )
    }
