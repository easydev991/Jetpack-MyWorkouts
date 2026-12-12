package com.myworkouts.ui.util

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.myworkouts.R
import com.myworkouts.domain.model.DeleteExerciseError

/**
 * Строковый ресурс типизированной ошибки удаления упражнения для
 * снекбара (спека «Ошибка удаления — типизированные причины в
 * снекбаре»). Чистая функция над `R.string` — единственный маппинг
 * (design D6): реюз `ExercisesScreen` и ExercisesDetailViewModel без
 * дубля `when`. Контракт — `DeleteErrorTextsTest`.
 */
@StringRes
internal fun deleteErrorResId(error: DeleteExerciseError): Int =
    when (error) {
        DeleteExerciseError.HasLinkedEntries ->
            R.string.exercise_delete_error_used_in_workouts
        DeleteExerciseError.StandardExercise ->
            R.string.exercise_delete_error_standard
        DeleteExerciseError.LastActive ->
            R.string.exercise_last_active_delete_error
        DeleteExerciseError.Other ->
            R.string.exercise_delete_error_generic
    }

/**
 * Локализованный текст ошибки удаления упражнения: резолвится на
 * уровне композиции (`stringResource` — `@Composable`).
 */
@Composable
internal fun deleteErrorText(error: DeleteExerciseError): String = stringResource(deleteErrorResId(error))
