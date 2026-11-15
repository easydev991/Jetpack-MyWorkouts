package com.myworkouts.data.db

import com.myworkouts.domain.model.ExerciseMeasuredBy

/**
 * Позиция шаблона стандартных упражнений (design D4) — «что предзаполнять»
 * без платформенных деталей.
 *
 * @property nameKey Ключ строкового ресурса `exercise_*` (`:app`) —
 *   имя без локализации; резолв в локализованное название — платформенный
 *   [standardExercises] (androidMain/iosMain)
 * @property category Имя-ключ категории (те же ключи, что в
 *   [standardCategories]; ссылка по имени — custom-categories, Decision 1)
 * @property measuredBy Тип измерения; дефолт `REPS` — большинство
 *   стандартных упражнений на повторы, `TIME` задают явно
 *   (бег, планка, скакалка)
 * @property iconNumber Номер иконки по фиксированной таблице
 *   exercise-icon-display (design Decision 5); литеральный `Int` —
 *   единый источник номеров (таблица `ExerciseIcons` остаётся в `:app`)
 *   закрепляет контракт-тест `StandardExercisesTemplateTest`
 */
data class StandardExerciseTemplate(
    val nameKey: String,
    val category: String,
    val measuredBy: ExerciseMeasuredBy = ExerciseMeasuredBy.REPS,
    val iconNumber: Int
)

/**
 * Шаблон из 13 стандартных упражнений — единый источник набора
 * (design D4): prepopulate каталога (callback первого создания БД),
 * пересев в `deleteAllData` и контракт-тесты. Порядок позиций сохранён
 * от прежнего app-списка; полнота и корректность набора — контракт
 * `StandardExercisesTemplateTest`.
 *
 * Планка переиспользует иконку отжиманий — отдельной иконки plank нет,
 * при появлении — пересмотреть.
 */
val standardExercisesTemplate: List<StandardExerciseTemplate> =
    listOf(
        StandardExerciseTemplate(nameKey = "exercise_pullups", category = "PULL", iconNumber = 13),
        StandardExerciseTemplate(
            nameKey = "exercise_australian_pullups",
            category = "PULL",
            iconNumber = 14
        ),
        StandardExerciseTemplate(nameKey = "exercise_squats", category = "LEGS", iconNumber = 18),
        StandardExerciseTemplate(nameKey = "exercise_pushups", category = "PUSH", iconNumber = 15),
        StandardExerciseTemplate(
            nameKey = "exercise_pushups_knees",
            category = "PUSH",
            iconNumber = 16
        ),
        StandardExerciseTemplate(nameKey = "exercise_lunges", category = "LEGS", iconNumber = 12),
        StandardExerciseTemplate(nameKey = "exercise_bars", category = "PUSH", iconNumber = 7),
        StandardExerciseTemplate(
            nameKey = "exercise_plank",
            category = "CORE",
            measuredBy = ExerciseMeasuredBy.TIME,
            iconNumber = 15
        ),
        StandardExerciseTemplate(nameKey = "exercise_crunches", category = "CORE", iconNumber = 8),
        StandardExerciseTemplate(
            nameKey = "exercise_hanging_leg_raises",
            category = "CORE",
            iconNumber = 1
        ),
        StandardExerciseTemplate(
            nameKey = "exercise_pistol_squats",
            category = "LEGS",
            iconNumber = 19
        ),
        StandardExerciseTemplate(
            nameKey = "exercise_running",
            category = "CARDIO",
            measuredBy = ExerciseMeasuredBy.TIME,
            iconNumber = 17
        ),
        StandardExerciseTemplate(
            nameKey = "exercise_jump_rope",
            category = "CARDIO",
            measuredBy = ExerciseMeasuredBy.TIME,
            iconNumber = 11
        )
    )
