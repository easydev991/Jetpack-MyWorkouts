package com.myworkouts.ui.screens.exercisedetail

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.R
import com.myworkouts.SubscriptionTimeoutRule
import com.myworkouts.analytics.NoopAnalyticsProvider
import com.myworkouts.crash.NoopCrashReporter
import com.myworkouts.domain.model.BackupEntry
import com.myworkouts.domain.model.Category
import com.myworkouts.domain.model.EntryListItem
import com.myworkouts.domain.model.EntryWithExercise
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseEntry
import com.myworkouts.domain.model.ExerciseMeasuredBy
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme
import com.myworkouts.ui.viewmodel.ExerciseDetailViewModel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flowOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.ClassRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Fake [WorkoutDataRepository] для androidTest: реактивный каталог +
 * pre-check набор id с записями + управляемый результат удаления
 * (паттерн FakeRepository из `ExercisesDeleteFlowTest`).
 */
private class FakeDetailRepository(
    initialCatalog: List<Exercise>
) : WorkoutDataRepository {
    val catalog = MutableStateFlow(initialCatalog)
    val linkedEntries = MutableStateFlow<Set<Long>>(emptySet())
    var deleteResult: Result<Unit> = Result.success(Unit)
    var backInvoked = false

    override fun exercises(query: String): Flow<List<Exercise>> = catalog

    override fun entries(): Flow<List<EntryListItem>> = MutableStateFlow(emptyList())

    override fun entryById(id: Long): Flow<EntryListItem?> = flowOf(null)

    override fun entriesWithExercise(): Flow<List<EntryWithExercise>> = MutableStateFlow(emptyList())

    override suspend fun addEntry(entry: ExerciseEntry): Result<Long> = Result.success(1L)

    override suspend fun addExercise(exercise: Exercise): Result<Long> = Result.success(1L)

    override suspend fun updateExercise(exercise: Exercise): Result<Unit> = Result.success(Unit)

    override suspend fun updateEntry(entry: ExerciseEntry): Result<Unit> = Result.success(Unit)

    override suspend fun getEntry(id: Long): Result<ExerciseEntry?> = Result.success(null)

    override suspend fun deleteEntry(id: Long): Result<Unit> = Result.success(Unit)

    override suspend fun deleteExercise(id: Long): Result<Unit> =
        deleteResult.also { result ->
            if (result.isSuccess) {
                catalog.value = catalog.value.filterNot { it.id == id }
            }
        }

    override suspend fun getExercise(id: Long): Result<Exercise?> =
        Result.success(catalog.value.firstOrNull { it.id == id })

    override fun exerciseIdsWithLinkedEntries(): Flow<Set<Long>> = linkedEntries

    override suspend fun getAllExercises(): Result<List<Exercise>> = Result.success(catalog.value)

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
 * UI-тесты экрана деталей упражнения (exercise-detail-screen, tasks 2.2/2.6):
 * реальный [ExerciseDetailScreen] + [ExerciseDetailViewModel] на
 * fake-репозитории (канон `ExercisesDeleteFlowTest`). Сценарии: навбар
 * по типу (стандартное — без действий, кастомное — «Изменить»/«Удалить»),
 * Error «не найдено» без действий, локализация заголовка, удаление из
 * просмотра (пре-чек → снекбар без алерта; алерт с именем; confirm-успех
 * → возврат к списку; отмена).
 */
@RunWith(AndroidJUnit4::class)
class ExerciseDetailScreenTest {
    @get:Rule
    val composeTestRule = createAndroidComposeRule(ComponentActivity::class.java)

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    private val customExercise =
        Exercise(
            id = 100L,
            name = "Жим",
            category = "PUSH",
            isCustom = true,
            comment = "широкий хват",
            createdAt = 1_721_200_000_000L,
            measuredBy = ExerciseMeasuredBy.REPS
        )

    private val standardExercise =
        Exercise(
            id = 200L,
            name = "Планка",
            category = "CORE",
            isCustom = false,
            comment = null,
            createdAt = 1_721_300_000_000L,
            measuredBy = ExerciseMeasuredBy.TIME
        )

    /** Регистрирует экран на fake-репозитории; возвращает fake для ассертов. */
    private fun setUpScreen(
        repository: FakeDetailRepository,
        exerciseId: Long,
        onBackClick: () -> Unit = {}
    ): FakeDetailRepository {
        composeTestRule.setContent {
            JetpackMyWorkoutsTheme {
                ExerciseDetailScreen(
                    viewModel =
                        viewModel(
                            factory =
                                ExerciseDetailViewModel.factory(
                                    repository,
                                    NoopAnalyticsProvider(),
                                    NoopCrashReporter(),
                                    exerciseId
                                )
                        ),
                    onBackClick = onBackClick,
                    onEditClick = {}
                )
            }
        }
        composeTestRule.waitForIdle()
        return repository
    }

    private fun waitRowVisible(name: String) {
        composeTestRule.waitUntil(TIMEOUT_MS) {
            composeTestRule
                .onAllNodesWithText(name)
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
    }

    /** Тап «Удалить» в навбаре (a11y-канал entry_list_menu_delete). */
    private fun tapDelete() {
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.entry_list_menu_delete))
            .onFirst()
            .performClick()
    }

    // ===== Навбар и содержимое =====

    /** Стандартное упражнение: заголовок и детали есть, действий «Изменить»/«Удалить» нет. */
    @Test
    fun top_bar_when_standard_exercise_then_no_actions() {
        val repository = FakeDetailRepository(listOf(standardExercise))
        setUpScreen(repository, standardExercise.id)
        waitRowVisible(standardExercise.name)

        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_detail_title))
            .assertIsDisplayed()
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.entry_list_menu_edit))
            .assertCountEquals(0)
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.entry_list_menu_delete))
            .assertCountEquals(0)
    }

    /** Кастомное упражнение: в навбаре обе кнопки «Изменить» и «Удалить». */
    @Test
    fun top_bar_when_custom_exercise_then_edit_and_delete_actions() {
        val repository = FakeDetailRepository(listOf(customExercise))
        setUpScreen(repository, customExercise.id)
        waitRowVisible(customExercise.name)

        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.entry_list_menu_edit))
            .assertIsDisplayed()
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.entry_list_menu_delete))
            .assertIsDisplayed()
    }

    /** Несуществующий id — заглушка «не найдено», действий нет. */
    @Test
    fun content_when_not_found_then_stub_without_actions() {
        val repository = FakeDetailRepository(initialCatalog = emptyList())
        setUpScreen(repository, exerciseId = 999L)

        composeTestRule.waitUntil(TIMEOUT_MS) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.exercise_detail_not_found))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_detail_not_found))
            .assertIsDisplayed()
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.entry_list_menu_edit))
            .assertCountEquals(0)
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.entry_list_menu_delete))
            .assertCountEquals(0)
    }

    /** Локализация заголовка: ru-локаль — ресурс exercise_detail_title. */
    @Test
    fun content_when_title_then_localized_in_ru() {
        val repository = FakeDetailRepository(listOf(customExercise))
        setUpScreen(repository, customExercise.id)

        assertEquals(
            "Заголовок экрана в ru-локали — «Упражнение»",
            "Упражнение",
            context.getString(R.string.exercise_detail_title)
        )
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_detail_title))
            .assertIsDisplayed()
    }

    // ===== Удаление из просмотра =====

    /** Пре-чек: у упражнения есть записи — снекбар, алерт не открывается. */
    @Test
    fun delete_when_linked_entries_then_snackbar_without_alert() {
        val repository = FakeDetailRepository(listOf(customExercise))
        repository.linkedEntries.value = setOf(customExercise.id)
        setUpScreen(repository, customExercise.id)
        waitRowVisible(customExercise.name)

        tapDelete()
        composeTestRule.waitForIdle()

        composeTestRule.waitUntil(TIMEOUT_MS) {
            composeTestRule
                .onAllNodesWithText(
                    context.getString(R.string.exercise_delete_error_used_in_workouts)
                ).fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.exercise_delete_dialog_title))
            .assertCountEquals(0)
    }

    /** Пре-чек прошёл — алерт подтверждения с именем упражнения. */
    @Test
    fun delete_when_no_linked_entries_then_alert_with_name() {
        val repository = FakeDetailRepository(listOf(customExercise))
        setUpScreen(repository, customExercise.id)
        waitRowVisible(customExercise.name)

        tapDelete()
        composeTestRule.waitForIdle()

        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_delete_dialog_title))
            .assertIsDisplayed()
        composeTestRule
            .onNodeWithText(
                context.getString(R.string.exercise_delete_dialog_text, customExercise.name)
            ).assertIsDisplayed()
    }

    /** Confirm при успехе — удаление в репозитории и возврат к списку (onBackClick). */
    @Test
    fun delete_when_confirmed_then_deleted_and_back_to_list() {
        val repository = FakeDetailRepository(listOf(customExercise))
        var backInvoked = false
        setUpScreen(repository, customExercise.id, onBackClick = { backInvoked = true })
        waitRowVisible(customExercise.name)

        tapDelete()
        composeTestRule.waitForIdle()
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_delete_dialog_confirm))
            .performClick()
        composeTestRule.waitForIdle()

        assertTrue("После confirm-успеха должен сработать возврат к списку", backInvoked)
        assertTrue(
            "Упражнение должно быть удалено из каталога",
            repository.catalog.value.none { it.id == customExercise.id }
        )
    }

    /** Отмена в алерте — алерт закрыт, возврата нет, упражнение на месте. */
    @Test
    fun delete_when_cancelled_then_stays_on_detail() {
        val repository = FakeDetailRepository(listOf(customExercise))
        var backInvoked = false
        setUpScreen(repository, customExercise.id, onBackClick = { backInvoked = true })
        waitRowVisible(customExercise.name)

        tapDelete()
        composeTestRule.waitForIdle()
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_delete_dialog_cancel))
            .performClick()
        composeTestRule.waitForIdle()

        composeTestRule
            .onAllNodesWithText(context.getString(R.string.exercise_delete_dialog_title))
            .assertCountEquals(0)
        assertTrue("Отмена не должна закрывать экран", !backInvoked)
        composeTestRule
            .onNodeWithText(customExercise.name)
            .assertIsDisplayed()
    }

    private companion object {
        const val TIMEOUT_MS: Long = 5_000L

        /** Таймаут подписки StateFlow — 100 мс на время тест-класса. */
        @JvmField
        @ClassRule
        val subscriptionTimeout = SubscriptionTimeoutRule()
    }
}
