package com.myworkouts.data.db

import android.content.Context

/**
 * Android-резолв шаблона [standardExercisesTemplate] в локализованные
 * [StandardExercise] (design D4).
 *
 * Строковые ресурсы `exercise_*` остаются в `:app` — `:shared` не может
 * ссылаться на `R`-класс `:app` (зависимость однонаправленная
 * `app→shared`, res-каталогов у `:shared` нет), поэтому ключи резолвятся
 * по имени через `getIdentifier`; расхождение ключа шаблона и ресурса
 * ловит рантайм-тест `StandardExercisesLocalizationTest`. Поведение
 * прежнее — локализация фиксируется строкой, прочитанной из ресурсов
 * текущей локали приложения в момент первого запуска
 * (design.md Decision 4, Risks).
 *
 * @return Список из ровно 13 записей «название + категория + тип
 *   измерения + номер иконки», без дублей
 */
fun standardExercises(context: Context): List<StandardExercise> =
    standardExercisesTemplate.map { template ->
        val nameRes =
            context.resources.getIdentifier(template.nameKey, "string", context.packageName)
        // getIdentifier возвращает 0 при опечатке ключа — падаем сразу
        // с именем ключа, а не NotFoundException без контекста
        check(nameRes != 0) { "Не найден строковый ресурс ${template.nameKey}" }
        StandardExercise(
            name = context.getString(nameRes),
            category = template.category,
            measuredBy = template.measuredBy,
            iconNumber = template.iconNumber
        )
    }
