package com.myworkouts.ui.screens.entry

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.MyWorkoutsApplication
import com.myworkouts.R
import com.myworkouts.analytics.NoopAnalyticsProvider
import com.myworkouts.crash.NoopCrashReporter
import com.myworkouts.data.db.WorkoutDatabase
import com.myworkouts.data.repository.RoomWorkoutDataRepository
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseEntry
import com.myworkouts.domain.model.ExerciseMeasuredBy
import com.myworkouts.domain.usecase.ReviewMilestoneDecider
import com.myworkouts.ui.review.ReviewSessionHolder
import com.myworkouts.ui.screens.exercisepicker.ExercisePickerScreen
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme
import com.myworkouts.ui.viewmodel.EntryCreateViewModel
import com.myworkouts.ui.viewmodel.ExercisePickerViewModel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate
import java.time.ZoneId

/**
 * Компонентный тест (exercises-archive §8.6, багфикс): реальная
 * [EntryCreateViewModel] поверх Room in-memory — запись ссылается на
 * заархивированное ДО открытия экрана упражнение X. Поле «Упражнение»
 * показывает X, сохранение заблокировано без изменений (инвариант
 * edit-режима), после изменения подходов запись сохраняется с тем же
 * `exerciseId = X.id` (spec «Редактирование записи, упражнение которой
 * в архиве»). Недоступность X в списке экрана выбора — проход 2
 * (дельта workout-entry-screen «исходное не возвращается через список»).
 */
@RunWith(AndroidJUnit4::class)
class EntryEditArchivedExerciseTest {
    @get:Rule
    val composeTestRule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    private lateinit var database: WorkoutDatabase
    private lateinit var repository: RoomWorkoutDataRepository

    private var exerciseId = 0L
    private var activeExerciseId = 0L
    private var entryId = 0L

    @Before
    fun setUp() {
        database =
            Room
                .inMemoryDatabaseBuilder(
                    ApplicationProvider.getApplicationContext(),
                    WorkoutDatabase::class.java
                ).allowMainThreadQueries()
                .build()
        repository = RoomWorkoutDataRepository(database, standardExercises = emptyList())
    }

    @After
    fun tearDown() {
        database.close()
    }

    /**
     * Ждёт подтверждения сохранения по двум независимым сигналам: факт
     * записи в БД (`sets == expectedSets`) ИЛИ `backClicked` (onSaved
     * вызывается строго после успешной записи). Пока сигнал не пришёл —
     * повторяет клик по «Сохранить»: одиночная инъекция могла уйти в окно
     * мягкой клавиатуры/анимацию инсетов, и `save()` тогда не вызывается
     * вовсе (прогон 2026-09-22: backClicked не приходил за 10 с при
     * canSave=true, isSaveError=false — клик съела клавиатура).
     * Запись в Room и onSaved идут последовательно, поэтому после
     * срабатывания любого сигнала БД уже актуальна — чтение в условии
     * безопасно.
     *
     * Таймаут ≠ «медленно»: [EntryCreateViewModel.save] молча выходит при
     * `!canSave`, а неудачное сохранение ставит `isSaveError` без навигации
     * — падаем со снимком состояния VM и БД, чтобы причина была в сообщении.
     */
    private fun awaitSaved(
        viewModel: EntryCreateViewModel,
        entryId: Long,
        expectedSets: Int,
        backClicked: () -> Boolean
    ) {
        try {
            composeTestRule.waitUntil(timeoutMillis = 20_000) {
                val saved =
                    backClicked() ||
                        runBlocking {
                            repository.getEntry(entryId).getOrNull()?.sets == expectedSets
                        }
                if (!saved) {
                    composeTestRule
                        .onNodeWithText(context.getString(R.string.entry_save))
                        .performClick()
                }
                saved
            }
        } catch (e: ComposeTimeoutException) {
            val s = viewModel.uiState.value
            val db = runBlocking { repository.getEntry(entryId).getOrNull() }
            throw IllegalStateException(
                "Сохранение не подтвердилось за 20 с: setsText=${s.setsText} " +
                    "canSave=${s.canSave} hasChanges=${s.hasChanges} " +
                    "isSaveError=${s.isSaveError} isEntryMissing=${s.isEntryMissing} " +
                    "dbSets=${db?.sets} dbExerciseId=${db?.exerciseId}",
                e
            )
        }
        // Запись в БД могла опередить навигацию (Main добирается до onSaved
        // после разблокировки потока): короткий добор без исключения —
        // чтобы assert ниже не падал на чистой гонке сигналов.
        runCatching {
            composeTestRule.waitUntil(2_000) { backClicked() }
        }
    }

    /**
     * Харнесс с пикером: форма на VM из [viewModelProvider] (перечитывается
     * на рекомпозиции — проход 2 подменяет VM) + экран выбора оверлеем
     * (exercise-picker-screen 3.6) с тем же путём результата
     * `onExerciseClick` → `onExercisePicked` активной VM — destination-wiring
     * savedStateHandle покрыт `ExercisePickerScreenTest`.
     */
    private fun setEditContentWithPicker(
        viewModelProvider: () -> EntryCreateViewModel,
        onBackClick: () -> Unit
    ) {
        composeTestRule.setContent {
            JetpackMyWorkoutsTheme {
                var pickerOpen by remember { mutableStateOf(false) }
                val pickerViewModel: ExercisePickerViewModel =
                    viewModel(factory = ExercisePickerViewModel.factory(repository))
                val currentViewModel = viewModelProvider()
                EntryCreateScreen(
                    viewModel = currentViewModel,
                    onBackClick = onBackClick,
                    onOpenSettings = {},
                    onOpenPicker = { pickerOpen = true }
                )
                if (pickerOpen) {
                    ExercisePickerScreen(
                        viewModel = pickerViewModel,
                        onExerciseClick = { pickedExerciseId ->
                            currentViewModel.onExercisePicked(pickedExerciseId)
                            pickerOpen = false
                        },
                        onCreateExerciseClick = {},
                        onBackClick = { pickerOpen = false }
                    )
                }
            }
        }
    }

    /** Запись с REPS-упражнением X; X заархивирован до открытия экрана. */
    private fun seedArchivedEntry() {
        runBlocking {
            // Дата минутной точности — как у записей, созданных приложением
            // (сохранение идёт через entryDateMillis); иначе черновик
            // префилла не совпадёт с оригиналом и hasChanges будет true.
            val seededDate =
                LocalDate
                    .now()
                    .minusDays(1)
                    .atTime(10, 0)
                    .atZone(ZoneId.systemDefault())
                    .toInstant()
                    .toEpochMilli()
            exerciseId =
                repository
                    .addExercise(
                        Exercise(
                            id = 0L,
                            name = "Жим лёжа",
                            category = "PUSH",
                            isCustom = true,
                            comment = null,
                            createdAt = 1L,
                            measuredBy = ExerciseMeasuredBy.REPS
                        )
                    ).getOrThrow()
            // Активное Y того же типа измерения — цель смены через пикер
            activeExerciseId =
                repository
                    .addExercise(
                        Exercise(
                            id = 0L,
                            name = "Отжимания",
                            category = "PUSH",
                            isCustom = true,
                            comment = null,
                            createdAt = 2L,
                            measuredBy = ExerciseMeasuredBy.REPS
                        )
                    ).getOrThrow()
            entryId =
                repository
                    .addEntry(
                        ExerciseEntry(
                            id = 0L,
                            exerciseId = exerciseId,
                            workoutId = null,
                            date = seededDate,
                            sets = 3,
                            reps = 10,
                            weightKg = null,
                            durationSec = null,
                            comment = null,
                            createdAt = 1L,
                            modifiedAt = 1L
                        )
                    ).getOrThrow()
            repository.setArchived(exerciseId, true).getOrThrow()
        }
    }

    /**
     * Компонентный тест (exercises-archive §8.6 + §8.10, багфикс): реальная
     * [EntryCreateViewModel] поверх Room in-memory. Оба сценария — в одном
     * тесте: compose-тест-раннер (v2) исполняет каждый тест в собственном
     * runTest, и viewModelScope-корутины VM, созданной во втором тесте,
     * интерференция между runTest'ами не исполняет (клик по «Сохранить»
     * не приводит к записи в БД). Внутри одного теста проблема
     * отсутствует, поэтому повторное открытие экрана — второй setContent
     * того же метода.
     *
     * Проход 1 (§8.6): запись ссылается на заархивированное ДО открытия
     * упражнение X. Поле показывает X, сохранение заблокировано без
     * изменений (инвариант edit-режима), после изменения подходов запись
     * сохраняется с тем же `exerciseId = X.id`.
     * Проход 2 (дельта workout-entry-screen «Смена архивного упражнения —
     * исходное не возвращается через список»): смена архивного X на
     * активное Y через экран выбора; X в списке пикера отсутствует —
     * вернуть исходное через список нельзя, сохранённая запись ссылается
     * на Y. Выбор идёт через пикер — харнесс в [setEditContentWithPicker].
     * Каталог ушел на экран-пикер (exercise-picker-screen 1.5), красный
     * до реворка — задача 3.6.
     */
    @Test
    fun entryEditScreen_when_exercise_archived_then_field_shows_it_and_save_after_change() {
        // Given — запись с архивным упражнением X открыта на редактирование
        seedArchivedEntry()
        var backClicked by mutableStateOf(false)
        var currentViewModel by mutableStateOf(editViewModel())
        setEditContentWithPicker(viewModelProvider = { currentViewModel }) { backClicked = true }

        // Then — поле «Упражнение» показывает X (загружен без фильтра архива)
        awaitExerciseFieldVisible("Жим лёжа")

        // Then — без изменений сохранение неактивно (инвариант edit-режима)
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_save))
            .assertIsNotEnabled()

        // When — изменены подходы
        composeTestRule
            .onNode(hasText(context.getString(R.string.entry_field_sets)))
            .performTextReplacement("4")
        // Фокус в текстовом поле открывает мягкую клавиатуру: в момент её
        // выезда/сдвига инсетов одиночная инъекция клика по «Сохранить»
        // (bottomBar с imePadding) может уйти в окно IME — save() тогда
        // не вызывается вовсе. Закрываем клавиатуру и ретраим клик в
        // [awaitSaved].
        Espresso.closeSoftKeyboard()
        composeTestRule.waitForIdle()

        // Then — сохранение разблокировано; запись обновлена с exerciseId = X.id
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_save))
            .assertIsEnabled()
            .performClick()
        awaitSaved(currentViewModel, entryId = entryId, expectedSets = 4) { backClicked }

        // Then — запись обновлена с exerciseId = X.id
        val saved = savedEntryFromDb()
        assertEquals("Упражнение записи не изменилось", exerciseId, saved.exerciseId)
        assertEquals("Изменение подходов сохранено", 4, saved.sets)
        assertTrue("После сохранения экран закрывается", backClicked)

        // Проход 2 — смена архивного X на активное Y: экран открывается
        // заново с новой VM на ту же запись
        val viewModel2 = editViewModel()
        composeTestRule.runOnIdle {
            backClicked = false
            currentViewModel = viewModel2
        }
        awaitExerciseFieldVisible("Жим лёжа")

        // When — смена архивного X на активное Y через экран выбора,
        // возврат стрелкой «назад» без изменения выбора
        changeArchivedToActiveViaPicker()

        // Then — поле показывает Y (по contentDescription оверлея:
        // семантика readOnly-поля поглощена, design D10)
        composeTestRule
            .onNodeWithContentDescription("Отжимания, ${context.getString(R.string.entry_field_exercise)}")
            .assertIsDisplayed()

        // When — изменены подходы, сохранение (4 → 5: правка относительно
        // сохранённого в проходе 1 значения)
        composeTestRule
            .onNode(hasText(context.getString(R.string.entry_field_sets)))
            .performTextReplacement("5")
        Espresso.closeSoftKeyboard()
        composeTestRule.waitForIdle()
        awaitSaved(viewModel2, entryId = entryId, expectedSets = 5) { backClicked }

        // Then — запись обновлена с exerciseId = Y.id: смена на активное
        // Y сохранена, запись больше не ссылается на архивное X (дельта
        // workout-entry-screen «исходное не возвращается через список»)
        val saved2 = savedEntryFromDb()
        assertEquals("Смена упражнения на Y сохранена", activeExerciseId, saved2.exerciseId)
        assertEquals("Изменение подходов сохранено", 5, saved2.sets)
        assertTrue("После сохранения экран закрывается", backClicked)
    }

    /** Новая `EntryCreateViewModel` на запись [entryId] — одинаков для обоих проходов. */
    private fun editViewModel(): EntryCreateViewModel =
        EntryCreateViewModel(
            repository = repository,
            nowProvider = { System.currentTimeMillis() },
            entryId = entryId,
            dataStore = (context.applicationContext as MyWorkoutsApplication).dataStore,
            analyticsProvider = NoopAnalyticsProvider(),
            isReviewEnabled = false,
            reviewCountersDataStore = (context.applicationContext as MyWorkoutsApplication).reviewCountersDataStore,
            reviewSessionHolder = ReviewSessionHolder(),
            reviewMilestoneDecider = ReviewMilestoneDecider(),
            crashReporter = NoopCrashReporter()
        )

    /** Поле упражнения показывает [name]: загрузка без фильтра архива +
     * видимость. Поиск по contentDescription оверлея — семантика
     * readOnly-поля поглощена (design D10). */
    private fun awaitExerciseFieldVisible(name: String) {
        composeTestRule.waitUntil(timeoutMillis = 5_000) {
            composeTestRule
                .onAllNodesWithContentDescription("$name, ${context.getString(R.string.entry_field_exercise)}")
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onNodeWithContentDescription("$name, ${context.getString(R.string.entry_field_exercise)}")
            .assertIsDisplayed()
    }

    /**
     * Проход 2, взаимодействие с пикером: открытие с поля (архивное X в
     * списке отсутствует — «Жим лёжа» только в поле формы за оверлеем),
     * смена на активное Y, повторное открытие (вернуть X через список
     * нельзя — «Жим лёжа» нет нигде) и закрытие стрелкой «назад». Стрелку
     * жмём явным кликом (последний узел «Назад» в дереве — TopAppBar
     * пикера поверх формы): системный back в оверлей-харнессе перехватил
     * бы подтверждение закрытия самой формы — после смены на Y у неё
     * несохранённые изменения.
     */
    private fun changeArchivedToActiveViaPicker() {
        // Клик по contentDescription оверлея поля (substring: поле с выбором —
        // «значение, лейбл»; design D10)
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.entry_field_exercise), substring = true)
            .performClick()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule.onAllNodesWithText("Отжимания").fetchSemanticsNodes().isNotEmpty()
        }
        // Архивное X не в списке пикера — только в поле формы за оверлеем
        composeTestRule
            .onAllNodesWithContentDescription("Жим лёжа, ${context.getString(R.string.entry_field_exercise)}")
            .assertCountEquals(1)
        composeTestRule.onNodeWithText("Отжимания").performClick()
        composeTestRule.waitForIdle()
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.entry_field_exercise), substring = true)
            .performClick()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.create_exercise))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onAllNodesWithContentDescription("Жим лёжа, ${context.getString(R.string.entry_field_exercise)}")
            .assertCountEquals(0)
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.back))
            .onLast()
            .performClick()
        composeTestRule.waitForIdle()
    }

    /** Отредактированная запись [entryId] из БД или падение теста. */
    private fun savedEntryFromDb(): ExerciseEntry =
        checkNotNull(runBlocking { repository.getEntry(entryId).getOrNull() }) {
            "Отредактированная запись должна остаться в БД"
        }
}
