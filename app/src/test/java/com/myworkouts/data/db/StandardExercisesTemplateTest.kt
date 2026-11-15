package com.myworkouts.data.db

import com.myworkouts.domain.model.ExerciseMeasuredBy
import com.myworkouts.ui.icons.ExerciseIcons
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/**
 * Контракт-тест шаблона стандартных упражнений [standardExercisesTemplate]
 * (move-data-to-common-main, задачи 1.3/1.4, design D4).
 *
 * После расщепления «шаблон ↔ локализация» имена в шаблоне — ключи
 * строковых ресурсов `exercise_*` (:app) без резолва; контракт проверяет
 * только структуру: 13 записей без дублей, категории — ключи из
 * [standardCategories], `TIME` — ровно бег/планка/скакалка. Локализация
 * ключей покрыта androidTest'ом `StandardExercisesLocalizationTest`.
 *
 * Второй контракт — иконки: номера в шаблоне литеральные `Int`, компилятор
 * их с `ExerciseIcons.byNumber` (:app) не связывает, а `resolve` при
 * неизвестном номере молча возвращает `null` — рассинхрон ловим здесь:
 * каждый `iconNumber` шаблона обязан присутствовать в таблице иконок
 * (громкий фейл вместо тихого исчезновения иконки).
 */
class StandardExercisesTemplateTest {
    @Test
    fun template_containsExactlyThirteenEntries() {
        // When
        val size = standardExercisesTemplate.size

        // Then
        assertEquals(13, size)
    }

    @Test
    fun template_nameKeysAreUnique() {
        // When
        val keys = standardExercisesTemplate.map { it.nameKey }

        // Then
        assertEquals(keys.size, keys.toSet().size)
    }

    @Test
    fun template_nameKeysAreResourceKeysWithoutLocalization() {
        // Given — ключи вида exercise_*: имена строковых ресурсов :app,
        // а не локализованные названия
        // Then
        standardExercisesTemplate.forEach { template ->
            assertTrue(
                template.nameKey.startsWith("exercise_"),
                "Ключ '${template.nameKey}' должен быть ключом ресурса exercise_*"
            )
        }
    }

    @Test
    fun template_categoriesAreStandardKeys() {
        // Given
        val standardNames = standardCategories.map { it.name }.toSet()

        // Then
        standardExercisesTemplate.forEach { template ->
            assertTrue(
                template.category in standardNames,
                "Категория '${template.category}' не из standardCategories"
            )
        }
    }

    @Test
    fun template_timeIsExactlyRunningPlankAndJumpRope() {
        // Given — тип измерения: бег, планка и скакалка — TIME, остальные
        // 10 — REPS (дефолт)
        val expectedTimeKeys =
            setOf(
                "exercise_running",
                "exercise_plank",
                "exercise_jump_rope"
            )

        // When
        val timeKeys =
            standardExercisesTemplate
                .filter { it.measuredBy == ExerciseMeasuredBy.TIME }
                .map { it.nameKey }
                .toSet()
        val repsCount =
            standardExercisesTemplate
                .count { it.measuredBy == ExerciseMeasuredBy.REPS }

        // Then
        assertEquals(expectedTimeKeys, timeKeys)
        assertEquals(10, repsCount)
    }

    @Test
    fun template_iconNumbersAllPresentInExerciseIconsTable() {
        // Given — литеральные Int шаблона с таблицей иконок :app
        // компилятором не связаны
        // Then
        standardExercisesTemplate.forEach { template ->
            assertTrue(
                template.iconNumber in ExerciseIcons.byNumber,
                "Иконка ${template.iconNumber} ('${template.nameKey}') отсутствует в ExerciseIcons.byNumber"
            )
        }
    }
}
