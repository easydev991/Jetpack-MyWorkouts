package com.myworkouts.data.repository

import android.database.sqlite.SQLiteConstraintException
import android.database.sqlite.SQLiteException
import com.myworkouts.data.db.ExerciseDao
import com.myworkouts.data.db.ExerciseEntity
import com.myworkouts.data.db.ExerciseEntryDao
import com.myworkouts.data.db.WorkoutDatabase
import com.myworkouts.domain.repository.LinkedEntriesDeletionException
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import io.mockk.unmockkAll
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

/**
 * JVM-тесты runtime safety net [RoomWorkoutDataRepository.deleteExercise]
 * (move-data 1.2): дискриминатор `isConstraintViolation` в `recoverCatching`
 * — `SQLiteConstraintException` после пройденного pre-check (запись
 * добавлена в параллельной сессии, race) маппится в
 * [LinkedEntriesDeletionException]; прочие SQLite-сбои (диск полон,
 * повреждённая БД) пробрасываются как есть. Pre-check-пути (есть записи,
 * стандартное, последнее активное) покрыты androidTest-ом
 * (`RoomWorkoutDataRepositoryTest`).
 *
 * Framework-классы SQLite на JVM — android.jar-стабы: конструирование
 * и `is`-чек допустимы, вызовы методов не нужны.
 */
class RoomWorkoutDataRepositoryDeleteExerciseTest {
    private lateinit var database: WorkoutDatabase
    private lateinit var exerciseDao: ExerciseDao
    private lateinit var exerciseEntryDao: ExerciseEntryDao
    private lateinit var repository: RoomWorkoutDataRepository

    private val exerciseId = 7L

    /** Кастомное активное упражнение, прошедшее все pre-check-и. */
    private val customExercise =
        ExerciseEntity(
            id = exerciseId,
            name = "Жим лёжа",
            category = "Грудь",
            isCustom = true,
            createdAt = 1_000L
        )

    @BeforeEach
    fun setUp() {
        database = mockk(relaxed = true)
        exerciseDao = mockk(relaxed = true)
        exerciseEntryDao = mockk(relaxed = true)
        every { database.exerciseDao() } returns exerciseDao
        every { database.exerciseEntryDao() } returns exerciseEntryDao
        coEvery { exerciseDao.getById(exerciseId) } returns customExercise
        // Pre-check пройден: записей нет; relaxed activeCount() = 0 —
        // guard «последнее активное» тоже не срабатывает
        coEvery { exerciseEntryDao.countByExerciseId(exerciseId) } returns 0
        repository =
            RoomWorkoutDataRepository(
                database = database,
                standardExercises = emptyList()
            )
    }

    @AfterEach
    fun tearDown() {
        unmockkAll()
    }

    @Test
    fun delete_exercise_when_delete_by_id_hits_constraint_violation_then_linked_entries_exception() =
        runTest {
            // Given: FK-констрейнт в момент deleteById (race с параллельной сессией)
            coEvery { exerciseDao.deleteById(exerciseId) } throws
                SQLiteConstraintException("FOREIGN KEY constraint failed")

            // When
            val result = repository.deleteExercise(exerciseId)

            // Then
            val exception = checkNotNull(result.exceptionOrNull())
            assertTrue(
                exception is LinkedEntriesDeletionException,
                "Констрейнт-сбой после пройденного pre-check маппится в LinkedEntriesDeletionException"
            )
        }

    @Test
    fun delete_exercise_when_delete_by_id_hits_other_sqlite_failure_then_rethrow() =
        runTest {
            // Given: не-констрейнт сбой БД после пройденного pre-check
            val diskFull = SQLiteException("disk I/O error")
            coEvery { exerciseDao.deleteById(exerciseId) } throws diskFull

            // When
            val result = repository.deleteExercise(exerciseId)

            // Then: пользователь видит ошибку БД, а не «у упражнения есть записи»
            val exception = checkNotNull(result.exceptionOrNull())
            assertTrue(
                exception === diskFull,
                "Не-констрейнт SQLite-сбой пробрасывается как есть, не маппится в HasLinkedEntries"
            )
        }
}
