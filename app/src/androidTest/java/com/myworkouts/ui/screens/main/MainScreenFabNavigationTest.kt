package com.myworkouts.ui.screens.main

import androidx.compose.runtime.Composable
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.MyWorkoutsApplication
import com.myworkouts.R
import com.myworkouts.analytics.NoopAnalyticsProvider
import com.myworkouts.crash.NoopCrashReporter
import com.myworkouts.domain.model.BackupEntry
import com.myworkouts.domain.model.Category
import com.myworkouts.domain.model.EntryListItem
import com.myworkouts.domain.model.EntryWithExercise
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseEntry
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.navigation.Screen
import com.myworkouts.navigation.Screen.EntryCreate
import com.myworkouts.review.ReviewFlowLauncherFactory
import com.myworkouts.ui.review.ReviewSessionHolder
import com.myworkouts.ui.viewmodel.MainViewModel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flowOf
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Навигационный тест FAB главного экрана: тап по FAB открывает маршрут
 * `entry_create` (NavHost-обёртка по образцу `MoreScreenTest`).
 *
 * `MainScreen` теперь принимает [MainViewModel] — конструкция через
 * `MainViewModel.factory` с in-memory репозиторием, review-параметры —
 * `isReviewEnabled = false` + flavor-лаунчер/хранилище/holder (гейт выключен,
 * поведение не меняется; add-rustore-in-app-review, 6.1)
 * (workout-entries-list, задача 5.5).
 */
@RunWith(AndroidJUnit4::class)
class MainScreenFabNavigationTest {
    @get:Rule
    val composeTestRule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    /**
     * In-memory [WorkoutDataRepository] на `MutableStateFlow`: каталог и
     * записи пустые — для FAB-теста этого достаточно (список не рендерится,
     * нужен только экран с FAB). Реализация [MainViewModel] сама подпишется
     * на пустой `entries()`.
     */
    private fun emptyRepository(): WorkoutDataRepository =
        object : WorkoutDataRepository {
            override fun exercises(query: String): Flow<List<Exercise>> = MutableStateFlow(emptyList())

            override fun entries(): Flow<List<EntryListItem>> = MutableStateFlow(emptyList())

            override fun entryById(id: Long): Flow<EntryListItem?> = flowOf(null)

            override fun entriesWithExercise(): Flow<List<EntryWithExercise>> = MutableStateFlow(emptyList())

            override suspend fun addEntry(entry: ExerciseEntry): Result<Long> = Result.success(0L)

            override suspend fun addExercise(exercise: Exercise): Result<Long> = Result.success(0L)

            override suspend fun updateExercise(exercise: Exercise): Result<Unit> = Result.success(Unit)

            override suspend fun updateEntry(entry: ExerciseEntry): Result<Unit> = Result.success(Unit)

            override suspend fun getEntry(id: Long): Result<ExerciseEntry?> = Result.success(null)

            override suspend fun deleteEntry(id: Long): Result<Unit> = Result.success(Unit)

            override suspend fun deleteExercise(id: Long): Result<Unit> = Result.success(Unit)

            override suspend fun getExercise(id: Long): Result<Exercise?> = Result.success(null)

            override fun exerciseIdsWithLinkedEntries(): Flow<Set<Long>> = MutableStateFlow(emptySet())

            override suspend fun getAllExercises(): Result<List<Exercise>> = error("Не используется в этом тесте")

            override suspend fun getAllEntries(): Result<List<ExerciseEntry>> = error("Не используется в этом тесте")

            // Новый метод контракта (entry-prefilled-reps-and-duration): заглушка.
            override suspend fun exerciseHistory(exerciseId: Long): Result<List<ExerciseEntry>> =
                error("Не используется в этом тесте")

            override suspend fun importData(
                categories: List<Category>,
                exercises: List<Exercise>,
                entries: List<BackupEntry>
            ): Result<Unit> = error("Не используется в этом тесте")

            override suspend fun deleteAllData(): Result<Unit> = error("Не используется в этом тесте")

            // Новые методы контракта (exercises-archive, §2.7): заглушки —
            // тест их не вызывает.

            override suspend fun setArchived(
                id: Long,
                isArchived: Boolean
            ): Result<Unit> = Result.success(Unit)

            override fun archivedExercises(): Flow<List<Exercise>> = MutableStateFlow(emptyList())

            override fun hasArchived(): Flow<Boolean> = MutableStateFlow(false)

            // Новый контракт категорий (custom-categories, этап 2): заглушки.
            override suspend fun addCategory(
                name: String,
                colorArgb: Int
            ): Result<Category> =
                Result.success(Category(id = 0L, name = name.trim(), colorArgb = colorArgb, isCustom = true))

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
     * Test-Harness: [MainScreen] стартовым destination + заглушка маршрута
     * создания записи — реальный экран тестируется отдельно
     * (`EntryCreateScreenTest`).
     */
    @Composable
    private fun MainScreenWithNavHost(
        repository: WorkoutDataRepository,
        onControllerReady: (NavHostController) -> Unit
    ) {
        val navController = rememberNavController()
        onControllerReady(navController)
        NavHost(navController = navController, startDestination = Screen.Main.route) {
            composable(Screen.Main.route) {
                MainScreen(
                    viewModel =
                        viewModel(
                            factory =
                                MainViewModel.factory(
                                    repository,
                                    NoopAnalyticsProvider(),
                                    NoopCrashReporter(),
                                    isReviewEnabled = false,
                                    reviewCountersDataStore =
                                        (context.applicationContext as MyWorkoutsApplication)
                                            .reviewCountersDataStore,
                                    reviewFlowLauncher = ReviewFlowLauncherFactory.create(context),
                                    reviewSessionHolder = ReviewSessionHolder()
                                )
                        ),
                    onAddEntryClick = { navController.navigate(EntryCreate.createRoute()) },
                    analyticsProvider = NoopAnalyticsProvider()
                )
            }
            composable(EntryCreate.route, arguments = EntryCreate.arguments) {
                // Заглушка — реальный экран тестируется отдельно.
            }
        }
    }

    @Test
    fun main_screen_when_fab_clicked_then_navigates_to_entry_create_route() {
        // Given
        lateinit var navController: NavHostController
        composeTestRule.setContent {
            MainScreenWithNavHost(
                repository = emptyRepository(),
                onControllerReady = { navController = it }
            )
        }

        // When — тап по FAB (contentDescription «Добавить тренировку»)
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.add_workout))
            .performClick()

        // Then — ждём, пока NavController обработает навигацию
        composeTestRule.waitForIdle()
        val actualRoute = navController.currentDestination?.route
        assertTrue(
            "Ожидался переход на маршрут \"${EntryCreate.route}\", " +
                "но текущий маршрут — \"$actualRoute\"",
            actualRoute == EntryCreate.route
        )
    }
}
