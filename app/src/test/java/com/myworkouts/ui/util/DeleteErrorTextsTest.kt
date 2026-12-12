package com.myworkouts.ui.util

import com.myworkouts.R
import com.myworkouts.domain.model.DeleteExerciseError
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

/**
 * JVM-тесты маппера «ошибка удаления упражнения → строковый ресурс
 * снекбара» (`ui/util/DeleteErrorTexts.kt`; вынесено из приватного
 * `deleteErrorText` в `ExercisesScreen.kt`, поведение не меняется).
 */
class DeleteErrorTextsTest {
    @Test
    fun delete_error_res_id_when_has_linked_entries_then_used_in_workouts() {
        assertEquals(
            R.string.exercise_delete_error_used_in_workouts,
            deleteErrorResId(DeleteExerciseError.HasLinkedEntries)
        )
    }

    @Test
    fun delete_error_res_id_when_standard_exercise_then_standard() {
        assertEquals(
            R.string.exercise_delete_error_standard,
            deleteErrorResId(DeleteExerciseError.StandardExercise)
        )
    }

    @Test
    fun delete_error_res_id_when_last_active_then_last_active() {
        assertEquals(
            R.string.exercise_last_active_delete_error,
            deleteErrorResId(DeleteExerciseError.LastActive)
        )
    }

    @Test
    fun delete_error_res_id_when_other_then_generic() {
        assertEquals(
            R.string.exercise_delete_error_generic,
            deleteErrorResId(DeleteExerciseError.Other)
        )
    }
}
