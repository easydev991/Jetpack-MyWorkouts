package com.myworkouts.ui.viewmodel

import android.util.Log
import com.myworkouts.analytics.AnalyticsEvent
import com.myworkouts.analytics.AppErrorOperation
import com.myworkouts.analytics.FakeAnalyticsProvider
import com.myworkouts.analytics.UserActionType
import com.myworkouts.domain.crash.FakeCrashReporter
import com.myworkouts.domain.model.BackupEntry
import com.myworkouts.domain.model.Category
import com.myworkouts.domain.model.DeleteExerciseError
import com.myworkouts.domain.model.EntryListItem
import com.myworkouts.domain.model.EntryWithExercise
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseEntry
import com.myworkouts.domain.repository.LastActiveExerciseException
import com.myworkouts.domain.repository.LinkedEntriesDeletionException
import com.myworkouts.domain.repository.StandardExerciseDeletionException
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.ui.state.ExerciseDetailUiState
import io.mockk.every
import io.mockk.mockkStatic
import io.mockk.unmockkStatic
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

/**
 * Fake [WorkoutDataRepository] для JVM-тестов [ExerciseDetailViewModel]
 * (образец — `EntryDetailFakeRepository`): реактивный каталог, пре-чек
 * связей и сценарий `deleteExercise` — единственное, что VM читает.
 *
 * Имя `ExerciseDetailViewModelFakeRepository` — чтобы не конфликтовать
 * с одноимёнными fake-классами других тестов (test source set — одна
 * единица компиляции).
 */
private class ExerciseDetailViewModelFakeRepository(
    initialCatalog: List<Exercise> = emptyList()
) : WorkoutDataRepository {
    val catalog = MutableStateFlow(initialCatalog)

    /** Управляемый набор id упражнений с записями (пре-чек `requestDelete`). */
    val linkedEntries: MutableStateFlow<Set<Long>> = MutableStateFlow(emptySet())

    /** Сценарий `deleteExercise`; по умолчанию успех. */
    var deleteExerciseResult: Result<Unit> = Result.success(Unit)

    /** Идентификаторы, переданные в [deleteExercise], в порядке вызова. */
    val deletedIds: MutableList<Long> = mutableListOf()

    override fun exercises(query: String): Flow<List<Exercise>> = catalog

    override fun exerciseIdsWithLinkedEntries(): Flow<Set<Long>> = linkedEntries

    override suspend fun deleteExercise(id: Long): Result<Unit> {
        deletedIds += id
        return deleteExerciseResult
    }

    override fun entryById(id: Long): Flow<EntryListItem?> = MutableStateFlow(null)

    override fun entries(): Flow<List<EntryListItem>> = MutableStateFlow(emptyList())

    override fun entriesWithExercise(): Flow<List<EntryWithExercise>> = MutableStateFlow(emptyList())

    override suspend fun addEntry(entry: ExerciseEntry): Result<Long> = Result.success(1L)

    override suspend fun addExercise(exercise: Exercise): Result<Long> = Result.success(1L)

    override suspend fun updateExercise(exercise: Exercise): Result<Unit> = Result.success(Unit)

    override suspend fun updateEntry(entry: ExerciseEntry): Result<Unit> = Result.success(Unit)

    override suspend fun getEntry(id: Long): Result<ExerciseEntry?> = Result.success(null)

    override suspend fun deleteEntry(id: Long): Result<Unit> = Result.success(Unit)

    override suspend fun getExercise(id: Long): Result<Exercise?> = Result.success(null)

    override suspend fun getAllExercises(): Result<List<Exercise>> = Result.success(emptyList())

    override suspend fun getAllEntries(): Result<List<ExerciseEntry>> = Result.success(emptyList())

    override suspend fun exerciseHistory(exerciseId: Long): Result<List<ExerciseEntry>> = Result.success(emptyList())

    override suspend fun importData(
        categories: List<Category>,
        exercises: List<Exercise>,
        entries: List<BackupEntry>
    ): Result<Unit> = Result.success(Unit)

    override suspend fun deleteAllData(): Result<Unit> = Result.success(Unit)

    override suspend fun setArchived(
        id: Long,
        isArchived: Boolean
    ): Result<Unit> = Result.success(Unit)

    override fun archivedExercises(): Flow<List<Exercise>> = MutableStateFlow(emptyList())

    override fun hasArchived(): Flow<Boolean> = MutableStateFlow(false)

    override suspend fun addCategory(
        name: String,
        colorArgb: Int
    ): Result<Category> = Result.success(Category(id = 0L, name = name.trim(), colorArgb = colorArgb, isCustom = true))

    override suspend fun updateCategory(
        id: Long,
        newName: String,
        colorArgb: Int
    ): Result<Unit> = Result.success(Unit)

    override suspend fun deleteCategory(id: Long): Result<Unit> = Result.success(Unit)

    override suspend fun setCategoryArchived(
        id: Long,
        isArchived: Boolean
    ): Result<Unit> = Result.success(Unit)

    override fun categories(): Flow<List<Category>> = MutableStateFlow(emptyList())

    override fun archivedCategories(): Flow<List<Category>> = MutableStateFlow(emptyList())

    override fun categoryNamesWithLinkedExercises(): Flow<Set<String>> = MutableStateFlow(emptySet())

    override suspend fun getAllCategories(): Result<List<Category>> = Result.success(emptyList())
}

/**
 * Unit-тесты [ExerciseDetailViewModel] (exercise-detail-screen, задачи
 * 1.1/1.2). Подписка на `uiState` — через `backgroundScope` (запускает
 * `WhileSubscribed`); значения читаются через `.value` после
 * `advanceUntilIdle` (образец — [EntryDetailViewModelTest]).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class ExerciseDetailViewModelTest {
    private lateinit var testDispatcher: TestDispatcher

    private val exercise =
        Exercise(
            id = 7L,
            name = "Разводка гантелей",
            category = "PUSH",
            isCustom = true,
            comment = "Лёгкий вариант",
            createdAt = 1_721_000_000_000L,
            iconNumber = 5
        )

    private lateinit var repository: ExerciseDetailViewModelFakeRepository
    private val fakeAnalytics = FakeAnalyticsProvider()
    private val fakeCrash = FakeCrashReporter()

    @BeforeEach
    fun setUp() {
        testDispatcher = StandardTestDispatcher()
        Dispatchers.setMain(testDispatcher)
        // Failure-ветки confirmDelete логируют через android.util.Log: на
        // JVM это stub, роняющий короутину (образец — ExercisesViewModelTest).
        mockkStatic(Log::class)
        every { Log.e(any(), any<String>()) } returns 0
        every { Log.e(any(), any<String>(), any<Throwable>()) } returns 0
        repository = ExerciseDetailViewModelFakeRepository(initialCatalog = listOf(exercise))
    }

    @AfterEach
    fun tearDown() {
        unmockkStatic(Log::class)
        Dispatchers.resetMain()
    }

    private fun createViewModel(exerciseId: Long = 7L): ExerciseDetailViewModel =
        ExerciseDetailViewModel(repository, fakeAnalytics, fakeCrash, exerciseId)

    private suspend fun kotlinx.coroutines.test.TestScope.subscribeUiState(viewModel: ExerciseDetailViewModel) {
        backgroundScope.launch { viewModel.uiState.collect { } }
    }

    @Test
    fun state_initial_before_subscription_then_loading() =
        runTest(testDispatcher) {
            // Given: VM создан, подписки нет
            val viewModel = createViewModel()

            // Then: до первой эмиссии — Loading (initialValue stateIn)
            assertEquals(ExerciseDetailUiState.Loading, viewModel.uiState.value)
        }

    @Test
    fun state_existing_id_then_success_with_exercise_data() =
        runTest(testDispatcher) {
            // Given: упражнение с id 7 есть в потоке каталога
            val viewModel = createViewModel(exerciseId = 7L)

            // When: подписка активна
            subscribeUiState(viewModel)
            advanceUntilIdle()

            // Then: Success с данными упражнения
            assertEquals(ExerciseDetailUiState.Success(exercise), viewModel.uiState.value)
        }

    @Test
    fun state_missing_id_then_error_not_eternal_loading() =
        runTest(testDispatcher) {
            // Given: id отсутствует в каталоге (удалено/заархивировано извне)
            val viewModel = createViewModel(exerciseId = 99L)

            // When: подписка активна
            subscribeUiState(viewModel)
            advanceUntilIdle()

            // Then: Error — не вечный Loading
            assertEquals(ExerciseDetailUiState.Error, viewModel.uiState.value)
        }

    @Test
    fun state_exercise_updated_in_flow_then_success_with_new_data() =
        runTest(testDispatcher) {
            // Given: VM подписан на существующее упражнение
            val viewModel = createViewModel(exerciseId = 7L)
            subscribeUiState(viewModel)
            advanceUntilIdle()

            // When: упражнение изменилось в потоке (реактивное обновление
            // после правки на экране редактирования)
            val updated = exercise.copy(name = "Новое название", comment = null)
            repository.catalog.value = listOf(updated)
            advanceUntilIdle()

            // Then: Success с новыми данными
            assertEquals(ExerciseDetailUiState.Success(updated), viewModel.uiState.value)
        }

    @Test
    fun request_delete_with_linked_entries_then_error_without_pending() =
        runTest(testDispatcher) {
            // Given: у упражнения есть связанные записи (пре-чек сработает;
            // кеш прогрет подпиской uiState — как на реальном экране)
            repository.linkedEntries.value = setOf(7L)
            val viewModel = createViewModel(exerciseId = 7L)
            subscribeUiState(viewModel)
            advanceUntilIdle()

            // When: запрос удаления
            viewModel.requestDelete()
            advanceUntilIdle()

            // Then: снекбар HasLinkedEntries, алерт не открыт
            assertEquals(DeleteExerciseError.HasLinkedEntries, viewModel.deleteError.value)
            assertFalse(viewModel.pendingDelete.value)
        }

    @Test
    fun request_delete_without_linked_entries_then_pending() =
        runTest(testDispatcher) {
            // Given: связей нет, pre-check прогрет подпиской uiState
            val viewModel = createViewModel(exerciseId = 7L)
            subscribeUiState(viewModel)
            advanceUntilIdle()

            // When: запрос удаления
            viewModel.requestDelete()
            advanceUntilIdle()

            // Then: алерт открыт, ошибки нет
            assertTrue(viewModel.pendingDelete.value)
            assertNull(viewModel.deleteError.value)
        }

    @Test
    fun cancel_delete_then_pending_cleared_and_repository_not_called() =
        runTest(testDispatcher) {
            // Given: алерт удаления открыт
            val viewModel = createViewModel(exerciseId = 7L)
            viewModel.requestDelete()

            // When: отмена
            viewModel.cancelDelete()
            advanceUntilIdle()

            // Then: pending снят, репозиторий не тронут
            assertFalse(viewModel.pendingDelete.value)
            assertTrue(repository.deletedIds.isEmpty())
        }

    @Test
    fun confirm_delete_success_then_on_deleted_called_once_and_pending_cleared() =
        runTest(testDispatcher) {
            // Given: алерт удаления открыт
            val viewModel = createViewModel(exerciseId = 7L)
            viewModel.requestDelete()
            var onDeletedCalls = 0

            // When: подтверждение удаления
            viewModel.confirmDelete(onDeleted = { onDeletedCalls++ })
            advanceUntilIdle()

            // Then: репозиторий вызван с id, DELETE залогирован,
            // onDeleted ровно раз, pending снят, ошибки нет
            assertEquals(listOf(7L), repository.deletedIds)
            assertEquals(
                listOf(AnalyticsEvent.UserAction(UserActionType.DELETE)),
                fakeAnalytics.events
            )
            assertEquals(1, onDeletedCalls)
            assertFalse(viewModel.pendingDelete.value)
            assertNull(viewModel.deleteError.value)
        }

    @Test
    fun confirm_delete_on_linked_entries_failure_then_typed_error_and_on_error_shown_resets() =
        runTest(testDispatcher) {
            // Given: race после пре-чека — FK-нарушение
            repository.deleteExerciseResult =
                Result.failure(LinkedEntriesDeletionException())
            val viewModel = createViewModel(exerciseId = 7L)
            viewModel.requestDelete()

            // When: подтверждение удаления
            viewModel.confirmDelete(onDeleted = { })
            advanceUntilIdle()

            // Then: типизированный снекбар, onDeleted не вызван
            assertEquals(DeleteExerciseError.HasLinkedEntries, viewModel.deleteError.value)

            // When: one-shot сброс
            viewModel.onErrorShown()

            // Then: ошибка снята
            assertNull(viewModel.deleteError.value)
        }

    @Test
    fun confirm_delete_on_standard_exercise_failure_then_standard_error() =
        runTest(testDispatcher) {
            // Given: попытка удалить стандартное упражнение
            repository.deleteExerciseResult =
                Result.failure(StandardExerciseDeletionException())
            val viewModel = createViewModel(exerciseId = 7L)
            viewModel.requestDelete()

            // When: подтверждение удаления
            viewModel.confirmDelete(onDeleted = { })
            advanceUntilIdle()

            // Then
            assertEquals(DeleteExerciseError.StandardExercise, viewModel.deleteError.value)
        }

    @Test
    fun confirm_delete_on_last_active_failure_then_last_active_error() =
        runTest(testDispatcher) {
            // Given: последнее активное упражнение
            repository.deleteExerciseResult =
                Result.failure(LastActiveExerciseException())
            val viewModel = createViewModel(exerciseId = 7L)
            viewModel.requestDelete()

            // When: подтверждение удаления
            viewModel.confirmDelete(onDeleted = { })
            advanceUntilIdle()

            // Then
            assertEquals(DeleteExerciseError.LastActive, viewModel.deleteError.value)
        }

    @Test
    fun confirm_delete_on_other_failure_then_generic_error_and_crash_logged() =
        runTest(testDispatcher) {
            // Given: прочий сбой репозитория
            val failure = Result.failure<Unit>(IllegalStateException("Ошибка БД"))
            repository.deleteExerciseResult = failure
            val viewModel = createViewModel(exerciseId = 7L)
            viewModel.requestDelete()

            // When: подтверждение удаления
            viewModel.confirmDelete(onDeleted = { })
            advanceUntilIdle()

            // Then: generic снекбар, сбой в crash-репортере, DELETE + AppError
            assertEquals(DeleteExerciseError.Other, viewModel.deleteError.value)
            assertEquals(1, fakeCrash.logged.size)
            val throwable = checkNotNull(failure.exceptionOrNull()) { "Фейл без исключения" }
            assertEquals(
                listOf(
                    AnalyticsEvent.UserAction(UserActionType.DELETE),
                    AnalyticsEvent.AppError(AppErrorOperation.DELETE_EXERCISE, throwable)
                ),
                fakeAnalytics.events
            )
        }
}
