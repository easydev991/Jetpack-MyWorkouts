package com.myworkouts.ui.screens.exercisepicker

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextReplacement
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.MainActivity
import com.myworkouts.MyWorkoutsApplication
import com.myworkouts.R
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseMeasuredBy
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Навигационные тесты экрана выбора упражнения (exercise-picker-screen,
 * 3.6, design D3): полный стек через реальную `MainActivity` с настоящей
 * навигацией и обменом результата через `savedStateHandle` (образец —
 * `RootScreenTest`).
 *
 * 1. «Поле → пикер → выбор → возврат с выбранным» — после выбора поле
 *    формы показывает упражнение, повторное открытие отмечает его
 *    галочкой (читается `KEY_SELECTED_EXERCISE_ID`).
 * 2. «Пикер → создание → сохранение → форма с новым упражнением» —
 *    сохранение убирает из стека и создание, и пикер; новое упражнение
 *    появляется в списке при следующем открытии.
 * 3. «Назад без выбора не меняет поле».
 * 4. «Кнопка создания доступна в результатах поиска» — лупа → запрос →
 *    совпадение и кнопка создания видны в полноэкранном поиске.
 * 5. «Пустой результат по центру экрана» — запрос без совпадений →
 *    «Ничего не найдено» и кнопка создания.
 *
 * Данные — вставка через продакшен-репозиторий процесса приложения
 * (`MyWorkoutsApplication.repository`): один инстанс Room, второй инстанс
 * на голом builder'е создавал рассинхрон первого открытия файла БД.
 * Имена упражнений уникальны на прогон — данные БД переживают прогоны.
 */
@RunWith(AndroidJUnit4::class)
class ExercisePickerScreenTest {
    @get:Rule
    val composeTestRule = createAndroidComposeRule(MainActivity::class.java)

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    /** Вставка упражнения через продакшен-репозиторий приложения. */
    private fun insertExercise(name: String) {
        val repository = (context.applicationContext as MyWorkoutsApplication).repository
        runBlocking {
            repository
                .addExercise(
                    Exercise(
                        id = 0L,
                        name = name,
                        category = "PUSH",
                        isCustom = true,
                        comment = null,
                        createdAt = System.currentTimeMillis(),
                        measuredBy = ExerciseMeasuredBy.REPS
                    )
                ).getOrThrow()
        }
    }

    /** Форма записи открыта (FAB на главном экране). */
    private fun openEntryForm() {
        composeTestRule.waitForIdle()
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.add_workout))
            .performClick()
        composeTestRule.waitUntil(timeoutMillis = 5_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.entry_create_title))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
    }

    /**
     * Экран выбора открыт кликом по полю. Сигнал — исчезновение заголовка
     * формы записи из дерева: в `NavHost` композируется только текущий
     * destination, так что отсутствие «Новой записи» означает, что пикер —
     * текущий экран (кнопка создания — последний элемент `LazyColumn`, без
     * скролла не композируется и сигналом служить не может).
     */
    private fun openPicker() {
        // Клик по contentDescription оверлея поля (семантика readOnly-поля
        // поглощена, design D10)
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.entry_field_exercise), substring = true)
            .performClick()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.entry_create_title))
                .fetchSemanticsNodes()
                .isEmpty()
        }
    }

    /** Нажимает кнопку «Создать упражнение» в пикере — последний элемент
     * списка, доскролливается до видимого состояния. */
    private fun clickCreateExerciseButton() {
        composeTestRule
            .onNode(hasScrollAction())
            .performScrollToNode(hasText(context.getString(R.string.create_exercise)))
        composeTestRule
            .onNodeWithText(context.getString(R.string.create_exercise))
            .performClick()
    }

    /** Системный «назад» — как в реальной навигации (popBackStack). */
    private fun pressSystemBack() {
        composeTestRule.runOnIdle {
            composeTestRule.activityRule.scenario.onActivity { activity ->
                activity.onBackPressedDispatcher.onBackPressed()
            }
        }
        composeTestRule.waitForIdle()
    }

    /**
     * Открывает полноэкранный поиск («лупа» в TopAppBar, design D6) и ждёт
     * появления поля ввода запроса — единственного редактируемого поля на
     * расширенном экране.
     */
    private fun openSearch() {
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.search))
            .performClick()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule.onAllNodes(hasSetTextAction()).fetchSemanticsNodes().isNotEmpty()
        }
    }

    /**
     * Сценарий «Кнопка создания доступна в результатах поиска» (design D6):
     * лупа → запрос — префикс имени (на один символ короче полного имени,
     * чтобы поле запроса не совпадало с искомой строкой) → совпадение и
     * кнопка создания видны в результатах.
     */
    @Test
    fun picker_when_search_query_has_match_then_result_and_create_button_shown() {
        // Given — кастомное REPS-упражнение с уникальным именем (совпадение
        // по уникальному префиксу — строка одна, кнопка создания видна)
        val exerciseName = "ПикерПоиск-${System.currentTimeMillis() % 100_000L}"
        insertExercise(exerciseName)
        openEntryForm()
        openPicker()

        // When — лупа → ввод запроса без последнего символа имени
        openSearch()
        composeTestRule
            .onNode(hasSetTextAction())
            .performTextReplacement(exerciseName.dropLast(1))
        Espresso.closeSoftKeyboard()
        composeTestRule.waitForIdle()

        // Then — совпадение отфильтровалось из репозитория и отображается;
        // кнопка создания — в списке результатов (spec «Кнопка создания
        // доступна в результатах поиска»). Ровно две копии: фоновый список
        // (тот же uiState) и список в оверлее расширенного поиска — вторая
        // доказывает, что контент оверлея рендерится
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule.onAllNodesWithText(exerciseName).fetchSemanticsNodes().isNotEmpty()
        }
        composeTestRule.onAllNodesWithText(exerciseName).assertCountEquals(2)
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.create_exercise))
            .assertCountEquals(2)
    }

    /**
     * Сценарий «Пустой результат по центру экрана» (design D6): запрос без
     * совпадений → «Ничего не найдено» и кнопка создания.
     */
    @Test
    fun picker_when_search_query_has_no_matches_then_no_results_and_create_button_shown() {
        openEntryForm()
        openPicker()

        // When — лупа → запрос, которого нет в каталоге
        openSearch()
        composeTestRule
            .onNode(hasSetTextAction())
            .performTextReplacement("НетСовпадений-${System.currentTimeMillis() % 100_000L}")
        Espresso.closeSoftKeyboard()
        composeTestRule.waitForIdle()

        // Then — «Ничего не найдено» и кнопка создания (spec «Android —
        // пустой результат по центру экрана»); ровно две копии — фоновый
        // список и оверлей расширенного поиска (контент оверлея рендерится)
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.search_no_results))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.search_no_results))
            .assertCountEquals(2)
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.create_exercise))
            .assertCountEquals(2)
    }

    /**
     * Заполняет открытый экран создания упражнения (имя [name] + категория
     * «Толкающие» — сохранение требует оба) и нажимает «Сохранить».
     * Клавиатура закрывается перед тапами по нижней части формы (канон
     * `ExerciseCreateScreenTest`); меню категории ожидается ретраем клика —
     * попап композируется кадром позже.
     */
    private fun fillAndSaveNewExercise(name: String) {
        composeTestRule
            .onNode(hasText(context.getString(R.string.exercise_field_name)))
            .performTextReplacement(name)
        Espresso.closeSoftKeyboard()
        composeTestRule.waitForIdle()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            val optionExists =
                composeTestRule
                    .onAllNodesWithText(context.getString(R.string.exercise_category_push))
                    .fetchSemanticsNodes()
                    .isNotEmpty()
            if (!optionExists) {
                composeTestRule
                    .onNode(hasText(context.getString(R.string.exercise_field_category)))
                    .performClick()
            }
            optionExists
        }
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercise_category_push))
            .performClick()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_save))
            .performClick()
    }

    /** Сценарий «Выбор упражнения возвращает с выбранным»: поле → пикер →
     * строка → форма с выбранным упражнением; повторное открытие — галочка
     * текущего выбора (spec «Текущий выбор отмечен галочкой»). */
    @Test
    fun picker_when_exercise_selected_then_form_shows_it_and_row_is_checked() {
        // Given — кастомное REPS-упражнение в каталоге (пользовательские
        // выше, новые раньше — строка наверху списка пикера)
        val exerciseName = "ПикерВыбор-${System.currentTimeMillis() % 100_000L}"
        insertExercise(exerciseName)
        openEntryForm()

        // When — выбор упражнения через экран выбора
        openPicker()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule.onAllNodesWithText(exerciseName).fetchSemanticsNodes().isNotEmpty()
        }
        composeTestRule.onNodeWithText(exerciseName).performClick()
        composeTestRule.waitForIdle()

        // Then — возврат на форму, поле показывает выбранное (по
        // contentDescription оверлея — семантика readOnly-поля поглощена,
        // design D10); типозависимое поле «Повторы» появилось (REPS)
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule
                .onAllNodesWithContentDescription("$exerciseName, ${context.getString(R.string.entry_field_exercise)}")
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_field_reps))
            .assertIsDisplayed()

        // When — повторное открытие экрана выбора
        openPicker()

        // Then — строка выбранного упражнения отмечена галочкой
        // («Выбрано» — contentDescription, design D10)
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.exercise_selected))
            .assertIsDisplayed()

        // Системный «назад» — возврат на форму без изменений
        pressSystemBack()
        composeTestRule
            .onNodeWithContentDescription("$exerciseName, ${context.getString(R.string.entry_field_exercise)}")
            .assertIsDisplayed()
    }

    /** Сценарий «Назад без выбора не меняет форму»: пикер открыт и закрыт
     * «назад» — поле с плейсхолдером, типозависимых полей нет. */
    @Test
    fun picker_when_back_without_selection_then_field_unchanged() {
        openEntryForm()

        // When — пикер открыт и закрыт «назад»
        openPicker()
        pressSystemBack()

        // Then — форма без изменений: плейсхолдер на месте, полей выполнения
        // нет (упражнение не выбрано)
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_create_title))
            .assertIsDisplayed()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_hint_select_exercise))
            .assertIsDisplayed()
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_field_reps))
            .assertCountEquals(0)
    }

    /**
     * Сценарий «Сохранение возвращает на форму записи с выбранным»:
     * пикер → создание → сохранение → сразу форма с новым упражнением,
     * стек без создания и пикера (системный «назад» ведёт на главный
     * экран); новое упражнение в списке при следующем открытии.
     */
    @Test
    fun picker_when_create_saved_then_form_shows_new_exercise_and_stack_popped() {
        val exerciseName = "ПикерСоздание-${System.currentTimeMillis() % 100_000L}"
        openEntryForm()
        openPicker()

        // When — кнопка создания → экран создания упражнения
        clickCreateExerciseButton()
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.exercise_create_title))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }

        // When — имя + категория, сохранение: создание и пикер убираются
        // из стека
        fillAndSaveNewExercise(exerciseName)

        // Then — форма записи с новым упражнением (REPS — «Повторы»; поле —
        // по contentDescription оверлея, design D10)
        composeTestRule.waitUntil(timeoutMillis = 10_000) {
            composeTestRule
                .onAllNodesWithContentDescription("$exerciseName, ${context.getString(R.string.entry_field_exercise)}")
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_field_reps))
            .assertIsDisplayed()

        // Then — стек: системный «назад» ведёт сразу на главный экран.
        // Форма после выбора содержит несохранённые изменения — back
        // показывает подтверждение закрытия (оно действует только на самой
        // форме записи, spec пикера), подтверждаем
        pressSystemBack()
        composeTestRule.waitUntil(timeoutMillis = 5_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.entry_confirm_close))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_confirm_close))
            .performClick()
        composeTestRule.waitUntil(timeoutMillis = 5_000) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.more_title))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_create_title))
            .assertCountEquals(0)

        // When — следующее открытие экрана выбора
        openEntryForm()
        openPicker()

        // Then — сохранённое упражнение в списке (spec «Новое упражнение
        // в списке при следующем открытии»)
        composeTestRule.onNodeWithText(exerciseName).assertIsDisplayed()
    }
}
