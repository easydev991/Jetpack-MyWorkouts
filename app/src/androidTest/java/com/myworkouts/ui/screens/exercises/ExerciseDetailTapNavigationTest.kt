package com.myworkouts.ui.screens.exercises

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.MyWorkoutsApplication
import com.myworkouts.R
import com.myworkouts.SubscriptionTimeoutRule
import com.myworkouts.analytics.AnalyticsEvent
import com.myworkouts.analytics.AnalyticsProvider
import com.myworkouts.analytics.NoopAnalyticsProvider
import com.myworkouts.analytics.UserActionType
import com.myworkouts.crash.NoopCrashReporter
import com.myworkouts.data.db.WorkoutDatabase
import com.myworkouts.data.repository.RoomWorkoutDataRepository
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseMeasuredBy
import com.myworkouts.review.ReviewFlowLauncherFactory
import com.myworkouts.ui.review.ReviewSessionHolder
import com.myworkouts.ui.screens.root.RootScreen
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme
import com.myworkouts.ui.viewmodel.ArchivedExercisesViewModel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.ClassRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.Locale

/**
 * Записывающий [AnalyticsProvider] для проверки user_action в точке тапа.
 */
private class RecordingAnalyticsProvider : AnalyticsProvider {
    val events = mutableListOf<AnalyticsEvent>()

    override fun log(event: AnalyticsEvent) {
        events.add(event)
    }
}

/**
 * UI-тесты тапа строки каталога и навигации к экрану деталей упражнения
 * (exercise-detail-screen, tasks 2.4/2.6): полный стек через реальный
 * [RootScreen] поверх Room in-memory (канон `EntryDetailScreenTest`) —
 * тап строки кастомного/стандартного открывает просмотр, long-press —
 * по-прежнему контекстное меню; событие `OPEN_EXERCISE_DETAIL` логируется
 * в точке тапа; строка архива некликабельна (переиспользуемая строка
 * без колбэка).
 */
@RunWith(AndroidJUnit4::class)
class ExerciseDetailTapNavigationTest {
    @get:Rule
    val composeTestRule = createAndroidComposeRule(ComponentActivity::class.java)

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    private lateinit var database: WorkoutDatabase
    private lateinit var repository: RoomWorkoutDataRepository
    private lateinit var initialLocale: Locale
    private val analytics = RecordingAnalyticsProvider()

    private val pendingAddWorkout = MutableStateFlow(false)

    private val customExercise =
        Exercise(
            id = 0L,
            name = "Жим",
            category = "PUSH",
            isCustom = true,
            comment = null,
            createdAt = 1_721_200_000_000L,
            measuredBy = ExerciseMeasuredBy.REPS
        )

    private val standardExercise =
        Exercise(
            id = 0L,
            name = "Планка",
            category = "CORE",
            isCustom = false,
            comment = null,
            createdAt = 1_721_300_000_000L,
            measuredBy = ExerciseMeasuredBy.TIME
        )

    @Before
    fun setUp() {
        initialLocale = Locale.getDefault()
        Locale.setDefault(Locale("ru"))
        val appContext = ApplicationProvider.getApplicationContext<Context>()
        database =
            Room
                .inMemoryDatabaseBuilder(appContext, WorkoutDatabase::class.java)
                .allowMainThreadQueries()
                .build()
        repository =
            RoomWorkoutDataRepository(
                database = database,
                standardExercises = emptyList()
            )
    }

    @After
    fun tearDown() {
        Locale.setDefault(initialLocale)
        // Настройка вкладки живёт в process-singleton DataStore — не
        // протекаем в соседние тесты
        runBlocking {
            (context.applicationContext as MyWorkoutsApplication)
                .dataStore
                .setShowExercisesTab(false)
        }
        database.close()
    }

    // ===== Helpers =====

    /** Вставляет упражнение в каталог, возвращает присвоенный id. */
    private fun insertExercise(exercise: Exercise): Long = runBlocking { repository.addExercise(exercise).getOrThrow() }

    /**
     * Полный стек [RootScreen] с записывающей аналитикой; каталог
     * отрисован на вкладке «Упражнения» (переход тапом по табу).
     */
    private fun setContentWithRootScreen() {
        // Вкладка «Упражнения» скрыта настройкой по умолчанию (exercises-tab);
        // включаем перед композицией, в tearDown возвращаем обратно
        runBlocking {
            (context.applicationContext as MyWorkoutsApplication)
                .dataStore
                .setShowExercisesTab(true)
        }
        composeTestRule.setContent {
            JetpackMyWorkoutsTheme {
                RootScreen(
                    dataStore = (context.applicationContext as MyWorkoutsApplication).dataStore,
                    repository = repository,
                    reviewCountersDataStore =
                        (context.applicationContext as MyWorkoutsApplication)
                            .reviewCountersDataStore,
                    reviewFlowLauncher = ReviewFlowLauncherFactory.create(context),
                    reviewSessionHolder = ReviewSessionHolder(),
                    analyticsProvider = analytics,
                    crashReporter = NoopCrashReporter(),
                    pendingAddWorkout = pendingAddWorkout
                )
            }
        }
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercises_title))
            .performClick()
        waitRowVisible(customExercise.name)
    }

    /** Ждёт появления строки с текстом [name] в дереве. */
    private fun waitRowVisible(name: String) {
        composeTestRule.waitUntil(TIMEOUT_MS) {
            composeTestRule
                .onAllNodesWithText(name)
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
    }

    /** Экран просмотра открыт: заголовок показан, нижний бар скрыт. */
    private fun assertDetailScreenOpened() {
        composeTestRule.waitForIdle()
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_detail_title))
            .assertIsDisplayed()
        composeTestRule.waitUntil(TIMEOUT_MS) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.more_title))
                .fetchSemanticsNodes()
                .isEmpty()
        }
    }

    // ===== Тап строки каталога =====

    /** Тап строки кастомного упражнения открывает экран просмотра. */
    @Test
    fun navigation_when_custom_row_tapped_then_detail_screen_opened() {
        insertExercise(customExercise)
        insertExercise(standardExercise)
        setContentWithRootScreen()

        composeTestRule
            .onNodeWithText(customExercise.name)
            .performClick()

        assertDetailScreenOpened()
    }

    /** Тап строки стандартного упражнения тоже открывает экран просмотра. */
    @Test
    fun navigation_when_standard_row_tapped_then_detail_screen_opened() {
        insertExercise(customExercise)
        insertExercise(standardExercise)
        setContentWithRootScreen()

        composeTestRule
            .onNodeWithText(standardExercise.name)
            .performClick()

        assertDetailScreenOpened()
    }

    /** Long-press на строке — по-прежнему контекстное меню, не навигация. */
    @Test
    fun navigation_when_long_press_then_context_menu_opened() {
        insertExercise(customExercise)
        insertExercise(standardExercise)
        setContentWithRootScreen()

        composeTestRule
            .onNodeWithText(customExercise.name)
            .performTouchInput { longClick() }
        composeTestRule.waitForIdle()

        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_list_menu_delete))
            .assertIsDisplayed()
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.exercise_detail_title))
            .assertCountEquals(0)
    }

    /** В точке тапа логируется user_action OPEN_EXERCISE_DETAIL. */
    @Test
    fun navigation_when_row_tapped_then_open_exercise_detail_logged() {
        insertExercise(customExercise)
        insertExercise(standardExercise)
        setContentWithRootScreen()

        composeTestRule
            .onNodeWithText(customExercise.name)
            .performClick()
        composeTestRule.waitForIdle()

        assertTrue(
            "Ожидалось событие OPEN_EXERCISE_DETAIL, события: ${analytics.events}",
            analytics.events.any {
                it is AnalyticsEvent.UserAction && it.action == UserActionType.OPEN_EXERCISE_DETAIL
            }
        )
    }

    /**
     * Строка архива некликабельна: тап не навигирует (переиспользуемая
     * [ExerciseListItemRow] на «Архиве» вызывается без колбэка).
     */
    @Test
    fun navigation_when_archived_row_tapped_then_no_navigation() {
        val id = insertExercise(customExercise)
        // Guard «последнее активное» (prevent-from-archiving-all): архивация
        // единственного упражнения упала бы — оставляем второе в каталоге
        insertExercise(standardExercise)
        runBlocking { repository.setArchived(id, isArchived = true) }
        composeTestRule.setContent {
            JetpackMyWorkoutsTheme {
                ArchivedExercisesScreen(
                    viewModel =
                        viewModel(
                            factory =
                                ArchivedExercisesViewModel.factory(repository, NoopAnalyticsProvider())
                        ),
                    onBackClick = {}
                )
            }
        }
        waitRowVisible(customExercise.name)

        composeTestRule
            .onNodeWithText(customExercise.name)
            .performClick()
        composeTestRule.waitForIdle()

        // Архивный экран остался открытым: экран просмотра не открыт,
        // строка на месте
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.exercise_detail_title))
            .assertCountEquals(0)
        waitRowVisible(customExercise.name)
    }

    private companion object {
        const val TIMEOUT_MS: Long = 5_000L

        /** Таймаут подписки StateFlow — 100 мс на время тест-класса. */
        @JvmField
        @ClassRule
        val subscriptionTimeout = SubscriptionTimeoutRule()
    }
}
