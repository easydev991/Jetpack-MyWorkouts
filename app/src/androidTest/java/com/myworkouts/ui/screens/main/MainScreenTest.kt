package com.myworkouts.ui.screens.main

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.res.Configuration
import android.graphics.Rect
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.R
import com.myworkouts.domain.model.EntryListItem
import com.myworkouts.ui.icons.EXERCISE_ICON_TEST_TAG
import com.myworkouts.ui.icons.ExerciseIcons
import com.myworkouts.ui.state.MainUiState
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs

/**
 * UI-тесты для [MainScreenContent] без ViewModel (workout-entries-list,
 * tasks 5.1/5.3). Логика VM покрыта `MainViewModelTest` в `app/src/test/`.
 *
 * Проверяет:
 * - рендер строк списка с названием и значением (5.1);
 * - форматы длительности в значении строки — «2 мин», «4 х 2 мин 30 сек»,
 *   «1 час» (change update-entry-list-duration-format, spec «Формат
 *   значения записи»);
 * - пустое состояние при `entries = emptyList()` (5.1);
 * - long-press → меню «Открыть»/«Изменить»/«Удалить» → алерт
 *   подтверждения → отмена/подтверждение (5.3);
 * - комментарий в строке записи: показ текста / скрытие при null-blank
 *   (mainscreen-itemrow-comment);
 * - иконка упражнения в строке записи (exercise-icon-display): назначенный
 *   номер — иконка слева от названия, `null`/неизвестный номер — иконки
 *   нет без падения, тёмная тема — тёмный вариант ресурса (эталонный
 *   экран по design Decision 6).
 *
 * Позиция DropdownMenu (регрессии «меню улетает под TopAppBar» и
 * «двойной учёт смещения списка») покрыта автоматическими тестами
 * `content_long_press_first_row_then_menu_at_press_point` и
 * `content_long_press_last_visible_row_then_menu_near_row_not_at_top` —
 * абсолютные координаты снимаются из accessibility-дерева через
 * UiAutomation, потому что семантика popup-контента живёт в
 * координатах popup-окна (задача 5.5 «ручная проверка» закрыта).
 */
@RunWith(AndroidJUnit4::class)
class MainScreenTest {
    @get:Rule
    val composeTestRule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    private val repsItem =
        EntryListItem(
            id = 1L,
            exerciseName = "Подтягивания",
            sets = 4,
            reps = 10,
            durationSec = null,
            date = 1_721_000_000_000L
        )

    private val timeItem =
        EntryListItem(
            id = 2L,
            exerciseName = "Планка",
            sets = 1,
            reps = null,
            durationSec = 20,
            date = 1_721_100_000_000L
        )

    /** Success для рендер-тестов: секции рендерер считает сам. */
    private fun success(
        entries: List<EntryListItem>,
        pendingDeleteId: Long? = null
    ): MainUiState.Success =
        MainUiState.Success(
            entries = entries,
            pendingDeleteId = pendingDeleteId
        )

    /**
     * Универсальный state для тестов: VM-слой здесь не нужен — тесты
     * подают готовые `MainUiState.Success` и проверяют рендер/колбэки.
     */
    private fun setContent(state: MainUiState) {
        composeTestRule.setContent {
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = state,
                        onAddEntryClick = {},
                        onRequestDelete = {},
                        onContextMenuItemChange = {},
                        onConfirmDelete = {},
                        onCancelDelete = {}
                    )
            )
        }
    }

    @Test
    fun content_when_entries_then_shows_each_row_with_name_and_value() {
        // Given — две записи: REPS (4×10) и TIME (1×20)
        setContent(success(listOf(repsItem, timeItem)))

        // Then — заголовок TopAppBar локализован (spec «MainScreen
        // renders with localized title»)
        composeTestRule
            .onNodeWithText(context.getString(R.string.workouts_title))
            .assertIsDisplayed()

        // Then — обе строки отображаются с названием упражнения
        composeTestRule.onNodeWithText(repsItem.exerciseName).assertIsDisplayed()
        composeTestRule.onNodeWithText(timeItem.exerciseName).assertIsDisplayed()

        // Then — значения формата «4 х 10» и «20 сек» (RU-разделитель)
        composeTestRule
            .onNodeWithText(
                context.getString(R.string.entry_value_separator).let { sep ->
                    "${repsItem.sets}$sep${repsItem.reps}"
                }
            ).assertIsDisplayed()
        composeTestRule
            .onNodeWithText(
                // Один подход — без разделителя: длительность форматируется
                // как на экране создания («20 сек»)
                "${timeItem.durationSec} " +
                    context.getString(R.string.entry_duration_seconds_short)
            ).assertIsDisplayed()

        // Then — заглушка пустого состояния не видна
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_list_empty))
            .assertCountEquals(0)
    }

    /**
     * Кнопка обзора (overview-screen, tasks 7.2): при непустом списке
     * иконка `DonutLarge` видна в TopAppBar.
     */
    @Test
    fun content_when_entries_then_overview_button_displayed() {
        // Given — список с одной записью
        setContent(success(listOf(repsItem)))

        // Then — кнопка обзора отображена (onNodeWithContentDescription
        // сам падает, если совпадение не ровно одно)
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.a11y_open_overview))
            .assertIsDisplayed()
    }

    /** Пустой список — кнопка обзора не рендерится (spec). */
    @Test
    fun content_when_empty_then_overview_button_not_rendered() {
        // Given — пустой список
        setContent(success(emptyList()))

        // Then — кнопки обзора нет
        composeTestRule
            .onAllNodesWithContentDescription(context.getString(R.string.a11y_open_overview))
            .assertCountEquals(0)
    }

    /** Тап по кнопке обзора вызывает [MainScreenState.onOverviewClick]. */
    @Test
    fun content_when_overview_button_clicked_then_calls_on_overview_click() {
        // Given — счётчик переходов в колбэке
        var overviewClicks = 0
        composeTestRule.setContent {
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = success(listOf(repsItem)),
                        onAddEntryClick = {},
                        onRequestDelete = {},
                        onContextMenuItemChange = {},
                        onConfirmDelete = {},
                        onCancelDelete = {},
                        onOverviewClick = { overviewClicks++ }
                    )
            )
        }

        // When — тап по кнопке обзора
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.a11y_open_overview))
            .performClick()
        composeTestRule.waitForIdle()

        // Then — колбэк вызван ровно один раз
        assertEquals(
            "Тап по кнопке обзора вызывает onOverviewClick ровно один раз",
            1,
            overviewClicks
        )
    }

    /**
     * Спец-сценарии длительности (spec «Формат значения записи»):
     * «2 мин» — нулевые секунды опускаются; «4 х 2 мин 30 сек» —
     * составная часть при нескольких подходах; «1 час» — слово из
     * plurals (максимум пикера — 3600 секунд).
     */
    @Test
    fun content_when_duration_entries_then_shows_minutes_composite_and_hour_values() {
        // Given — записи 1×120 сек, 4×150 сек и 1×3600 сек
        val separator = context.getString(R.string.entry_value_separator)
        val minutesShort = context.getString(R.string.entry_duration_minutes_short)
        val secondsShort = context.getString(R.string.entry_duration_seconds_short)
        val minuteItem = timeItem.copy(id = 11L, sets = 1, durationSec = 120)
        val compositeItem = timeItem.copy(id = 12L, sets = 4, durationSec = 150)
        val hourItem = timeItem.copy(id = 13L, sets = 1, durationSec = 3600)
        setContent(success(listOf(minuteItem, compositeItem, hourItem)))

        // Then — «2 мин»: нулевая часть секунд опускается
        composeTestRule
            .onNodeWithText("2 $minutesShort")
            .assertIsDisplayed()

        // Then — «4 х 2 мин 30 сек»: несколько подходов — через разделитель
        composeTestRule
            .onNodeWithText("4$separator" + "2 $minutesShort 30 $secondsShort")
            .assertIsDisplayed()

        // Then — «1 час»: слово «час» из plurals-ресурса
        composeTestRule
            .onNodeWithText(
                context.resources.getQuantityString(R.plurals.entry_duration_hours, 1, 1)
            ).assertIsDisplayed()
    }

    @Test
    fun content_when_empty_then_shows_placeholder_and_no_rows() {
        // Given — пустой список
        setContent(success(emptyList()))

        // Then — заглушка с текстом «Добавьте первую запись»
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_empty))
            .assertIsDisplayed()

        // Then — названий упражнений из списка нет
        composeTestRule
            .onAllNodesWithText(repsItem.exerciseName)
            .assertCountEquals(0)
        composeTestRule
            .onAllNodesWithText(timeItem.exerciseName)
            .assertCountEquals(0)
    }

    /**
     * Полный сценарий long-press: открытие меню, переход в алерт,
     * отмена (запись остаётся), повторный переход в алерт, подтверждение
     * (onRequestDelete вызван, onConfirmDelete вызван).
     *
     * Меню/алерт управляются локально в Composable — тест держит свой
     * `mutableStateOf` для эмуляции поведения `MainScreen` (VM-обёртки),
     * который на этом уровне уже не тестируется (есть [MainScreenFabNavigationTest]).
     */
    @Test
    fun content_long_press_open_menu_then_delete_opens_alert_then_cancel_keeps_then_confirm_calls_delete() {
        // Given — экран с одной записью и локальным состоянием меню/диалога,
        // как в реальном `MainScreen` (вызывающий код склеивает стейт-машину).
        val counters = DeleteFlowCounters()
        setDeleteFlowContent(counters)

        // Then — сначала нет ни меню, ни диалога
        assertNoContextMenuAndDialog()

        // When — long-press по первой строке с упражнением
        openContextMenuOnEntry(repsItem.exerciseName)

        // Then — колбэк long-press был вызван
        assertEquals(
            "onContextMenuItemChange должен быть вызван один раз",
            1,
            counters.menuChanges
        )

        // Then — трёхпунктовое меню появилось: «Открыть», «Изменить»,
        // «Удалить» (workout-detail-view)
        assertContextMenuItemsExist()

        // When — тап по пункту «Удалить» в меню
        clickContextMenuItem(R.string.entry_list_menu_delete)

        // Then — алерт подтверждения открыт
        assertDeleteAlertShown(repsItem.exerciseName)
        assertEquals(
            "onRequestDelete должен быть вызван один раз при клике «Удалить» в меню",
            1,
            counters.pendingDeletes.size
        )
        assertEquals(
            "onRequestDelete должен быть вызван с id записи",
            listOf(repsItem.id),
            counters.pendingDeletes
        )

        // When — отмена в алерте
        clickContextMenuItem(R.string.cancel)

        // Then — алерт закрыт
        assertDeleteDialogClosed()
        assertEquals(
            "cancelDelete должен быть вызван один раз",
            1,
            counters.cancelled
        )
        assertEquals(
            "confirmDelete не должен быть вызван после отмены",
            0,
            counters.confirmed
        )

        // When — повторный long-press и подтверждение удаления
        openContextMenuOnEntry(repsItem.exerciseName)
        clickContextMenuItem(R.string.entry_list_menu_delete)
        assertDeleteAlertShown(repsItem.exerciseName)
        // В алерте также есть пункт с текстом «Удалить» (confirm-кнопка):
        // он уже отображается — кликаем по нему.
        clickContextMenuItem(R.string.entry_list_menu_delete)

        // Then — confirmDelete вызван, алерт закрыт
        assertEquals(
            "confirmDelete должен быть вызван один раз при подтверждении",
            1,
            counters.confirmed
        )
        assertDeleteDialogClosed()
        assertTrue(
            "onRequestDelete должен быть вызван дважды (отмена + подтверждение)",
            counters.pendingDeletes.size == 2
        )
    }

    /** Счётчики колбэков delete-флоу (см. тест content_long_press_open_menu…). */
    private class DeleteFlowCounters {
        val pendingDeletes = mutableListOf<Long>()
        var menuChanges = 0
        var confirmed = 0
        var cancelled = 0
    }

    /**
     * Контент delete-флоу: одна запись и локальный стейт меню/диалога,
     * как в реальном `MainScreen` (VM-обёртки на этом уровне не тестируются —
     * есть [MainScreenFabNavigationTest]).
     */
    private fun setDeleteFlowContent(counters: DeleteFlowCounters) {
        composeTestRule.setContent {
            var menu by remember { mutableStateOf<ContextMenuState?>(null) }
            var pendingId by remember { mutableStateOf<Long?>(null) }
            val stateValue = pendingId
            val currentState = success(listOf(repsItem), pendingDeleteId = stateValue)
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = currentState,
                        contextMenu = menu,
                        onAddEntryClick = {},
                        onContextMenuItemChange = {
                            counters.menuChanges++
                            menu = it
                        },
                        onRequestDelete = { item ->
                            menu = null
                            counters.pendingDeletes += item.id
                            pendingId = item.id
                        },
                        onConfirmDelete = {
                            counters.confirmed++
                            pendingId = null
                        },
                        onCancelDelete = {
                            counters.cancelled++
                            pendingId = null
                        }
                    )
            )
        }
    }

    /** Ни контекстного меню, ни диалога подтверждения не показано. */
    private fun assertNoContextMenuAndDialog() {
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_list_delete_dialog_title))
            .assertCountEquals(0)
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_list_menu_delete))
            .assertCountEquals(0)
    }

    /** Long-press по строке [entryName] и стабилизация композиции. */
    private fun openContextMenuOnEntry(entryName: String) {
        composeTestRule
            .onNodeWithText(entryName)
            .performTouchInput { longClick() }
        composeTestRule.waitForIdle()
    }

    /** Трёхпунктовое меню присутствует: «Открыть», «Изменить», «Удалить». */
    private fun assertContextMenuItemsExist() {
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_view))
            .assertExists()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_edit))
            .assertExists()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_delete))
            .assertExists()
    }

    /** Тап по пункту контекстного меню/алерта с текстом [labelRes]. */
    private fun clickContextMenuItem(labelRes: Int) {
        composeTestRule
            .onNodeWithText(context.getString(labelRes))
            .performClick()
        composeTestRule.waitForIdle()
    }

    /** Алерт подтверждения удаления открыт: заголовок и сообщение с именем. */
    private fun assertDeleteAlertShown(entryName: String) {
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_delete_dialog_title))
            .assertExists()
        composeTestRule
            .onNodeWithText(
                context
                    .getString(
                        R.string.entry_list_delete_dialog_message,
                        entryName
                    )
            ).assertExists()
    }

    /** Алерт подтверждения удаления закрыт. */
    private fun assertDeleteDialogClosed() {
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_list_delete_dialog_title))
            .assertCountEquals(0)
    }

    /**
     * Позиция меню у нижней границы списка (workout-entries-list:
     * «меню у точки нажатия» — та же формула offset, что и на экране
     * упражнений). Регрессия: первый кандидат
     * `DropdownMenuPositionProvider` не проходит проверку влезания у
     * нижней строки, лестница M3 уходит в фолбэки, трактующие
     * отрицательный offset относительно верха якоря, — меню улетает к
     * TopAppBar. У главного экрана трёхпунктовое меню и фолбэки
     * отсекаются margin-проверкой, но латентная полоса (нижние
     * десятки px списка) существует — тест фиксирует её закрытие.
     *
     * Ассерт: верх меню в нижней половине окна (привязка к bounds
     * строки была бы хрупкой — у обрезанной строки они = видимой части;
     * регрессия даёт разрыв в тысячи px).
     */
    @Test
    fun content_long_press_last_visible_row_then_menu_near_row_not_at_top() {
        // Given — 15 записей по одной в день: вьюпорт переполнен,
        // локальный стейт меню — как в реальном MainScreen
        val items = overflowItems()
        composeTestRule.setContent {
            var menu by remember { mutableStateOf<ContextMenuState?>(null) }
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = success(items),
                        contextMenu = menu,
                        onAddEntryClick = {},
                        onContextMenuItemChange = { menu = it },
                        onRequestDelete = {},
                        onConfirmDelete = {},
                        onCancelDelete = {}
                    ),
                // Хостинг-отступы — имитация RootScreen продакшена:
                // верхний хром делает полосу регрессии (`anchorTop −
                // 300px`) ненулевой, нижний (NavigationBar) даёт первому
                // кандидату размещения место для «меню в точке нажатия»
                modifier = Modifier.padding(top = 72.dp, bottom = 104.dp)
            )
        }
        composeTestRule.waitForIdle()

        // Нижняя полностью видимая строка списка. Фильтр отсекает
        // lookahead-узлы LazyColumn: скомпонованные за вьюпортом строки
        // имеют нулевые bounds и top за нижней границей окна.
        val windowHeight = rootWindowHeight()
        val lastRow =
            fullyVisibleRows(items.map { it.exerciseName })
                .maxByOrNull { (_, node) -> node.positionInWindow.y }
        checkNotNull(lastRow) { "Ни одной полностью видимой строки списка не найдено" }
        val (lastName, rowNode) = lastRow

        // When — long-press по нижней строке, у её нижнего края (90%
        // высоты): центр строки попадает на границу «лестничного» band'а
        // DropdownMenuPositionProvider и тест нестабилен, край строки —
        // глубоко в полосе бага
        composeTestRule
            .onNodeWithText(lastName)
            .performTouchInput { longClick(percentOffset(0.5f, 0.9f)) }
        composeTestRule.waitForIdle()

        // Then — меню открыто
        val deleteText = context.getString(R.string.entry_list_menu_delete)
        composeTestRule
            .onNodeWithText(deleteText)
            .assertExists()

        // Then — меню у нажатой строки, а не у верхней границы экрана:
        // верх пункта меню в нижней половине окна. Абсолютную позицию
        // снимаем из accessibility-дерева через UiAutomation (семантика
        // popup-контента живёт в координатах popup-окна и экранную
        // позицию не отражает). Граница «нижняя половина» устойчива к
        // вёрстке, а регрессия «меню у TopAppBar» даёт разрыв в тысячи px
        // и надёжно валит ассерт
        val menuTop = findTextBoundsInScreen(deleteText).top
        val rowTop = rowNode.positionInWindow.y
        assertTrue(
            "Меню (top=$menuTop) должно открываться в нижней половине окна " +
                "(высота $windowHeight) у нажатой строки (top=$rowTop), " +
                "а не у верхней границы экрана",
            menuTop >= windowHeight / 2
        )
    }

    /**
     * Ищет узел с текстом [text] во всех окнах (popup меню — отдельное
     * окно) и возвращает его bounds в экранных координатах.
     */
    private fun findTextBoundsInScreen(text: String): Rect {
        try {
            // Popup-окно прикрепляется к accessibility-дереву с лагом в
            // кадр-два после compose-композиции — ждём через waitUntil
            composeTestRule.waitUntil(timeoutMillis = 3_000) {
                findTextBoundsInTree(text) != null
            }
        } catch (e: ComposeTimeoutException) {
            throw IllegalStateException(
                "Узел с текстом \"$text\" не найден в accessibility-дереве",
                e
            )
        }
        return checkNotNull(findTextBoundsInTree(text)) {
            "Узел с текстом \"$text\" исчез из дерева после waitUntil"
        }
    }

    /** Разовый поиск узла с текстом [text] во всех окнах: bounds или null. */
    private fun findTextBoundsInTree(text: String): Rect? {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        // Флаг интерактивных окон: без него automation.windows отдаёт не
        // все окна, а popup меню — отдельное окно
        automation.serviceInfo =
            automation.serviceInfo.apply {
                flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            }
        val roots =
            buildList {
                automation.rootInActiveWindow?.let(::add)
                automation.windows.forEach { window -> window.root?.let(::add) }
            }

        // Обход дерева вручную: findAccessibilityNodeInfosByText на
        // этом дереве стабильно не находит текст
        fun walk(node: AccessibilityNodeInfo): Rect? {
            if (node.text?.toString() == text) {
                val bounds = Rect()
                node.getBoundsInScreen(bounds)
                if (!bounds.isEmpty) return bounds
            }
            return (0 until node.childCount).firstNotNullOfOrNull { i ->
                node.getChild(i)?.let(::walk)
            }
        }
        return roots.firstNotNullOfOrNull(::walk)
    }

    /** Высота корня композиции в window-координатах. */
    private fun rootWindowHeight(): Float =
        composeTestRule
            .onRoot()
            .fetchSemanticsNode()
            .boundsInWindow.height

    /**
     * Полностью видимые строки списка (имя, узел): строки с нулевыми
     * bounds (lookahead LazyColumn за вьюпортом) и частично обрезанные
     * отсечены.
     */
    private fun fullyVisibleRows(names: List<String>): List<Pair<String, SemanticsNode>> =
        names
            .mapNotNull { name ->
                composeTestRule
                    .onAllNodesWithText(name)
                    .fetchSemanticsNodes()
                    .firstOrNull()
                    ?.let { name to it }
            }.filter { (_, node) ->
                val bounds = node.boundsInWindow
                bounds.height > 0 &&
                    bounds.top >= 0 &&
                    bounds.bottom <= rootWindowHeight()
            }

    /** [count] записей по одной в день — вьюпорт переполнен. */
    private fun overflowItems(count: Int = 15): List<EntryListItem> =
        (1..count).map { i ->
            EntryListItem(
                id = i.toLong(),
                exerciseName = "Запись %02d".format(i),
                sets = 1,
                reps = 10,
                durationSec = null,
                date = 1_721_000_000_000L + i * 86_400_000L
            )
        }

    /**
     * Меню у точки нажатия на ВЕРХНЕЙ строке списка: верх первого пункта
     * меню совпадает с точкой long-press в пределах двух высот строки.
     * Регрессия «двойной учёт смещения»: place якоря в координатах корня
     * внутри узла списка смещает меню вниз ровно на смещение списка в
     * окне (сотни px) — ассерт её ловит. Верхняя строка обязательна: у
     * средних/нижних смещённый вниз якорь не влезает вниз экрана,
     * лестница флипает меню низом к точке нажатия и сдвиг МАСКИРУЕТСЯ.
     */
    @Test
    fun content_long_press_first_row_then_menu_at_press_point() {
        // Given — 15 записей по одной в день: вьюпорт переполнен,
        // локальный стейт меню — как в реальном MainScreen
        val items = overflowItems()
        composeTestRule.setContent {
            var menu by remember { mutableStateOf<ContextMenuState?>(null) }
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = success(items),
                        contextMenu = menu,
                        onAddEntryClick = {},
                        onContextMenuItemChange = { menu = it },
                        onRequestDelete = {},
                        onConfirmDelete = {},
                        onCancelDelete = {}
                    ),
                modifier = Modifier.padding(top = 72.dp, bottom = 104.dp)
            )
        }
        composeTestRule.waitForIdle()

        // ПЕРВАЯ полностью видимая строка (верх списка)
        val visibleRows = fullyVisibleRows(items.map { it.exerciseName })
        check(visibleRows.isNotEmpty()) { "Ни одной полностью видимой строки списка" }
        // Верхняя по Y (не по порядку items): LazyListState — rememberSaveable
        // и переживает пересоздание Activity между тестами класса
        val (firstName, firstRow) = visibleRows.minBy { it.second.positionInWindow.y }
        val pressY = firstRow.positionInWindow.y + firstRow.boundsInWindow.height * 0.9f

        // When — long-press по верхней строке
        composeTestRule
            .onNodeWithText(firstName)
            .performTouchInput { longClick(percentOffset(0.5f, 0.9f)) }
        composeTestRule.waitForIdle()

        // Then — меню открыто. Верх меню меряем по ПЕРВОМУ пункту
        // «Открыть» (не по «Удалить» — он третий, его текст на 2 пункта
        // ниже верха окна меню; у exercises-теста пункт один, там
        // разница незаметна)
        val viewText = context.getString(R.string.entry_list_menu_view)
        composeTestRule
            .onNodeWithText(viewText)
            .assertExists()
        composeTestRule.waitForIdle()

        // Then — верх первого пункта меню у точки нажатия
        val menuTop = findTextBoundsInScreen(viewText).top
        val rowHeight = firstRow.boundsInWindow.height
        assertTrue(
            "Верх меню (пункт «Открыть», top=$menuTop) должен совпадать с " +
                "точкой нажатия (pressY=$pressY, строка $firstName) " +
                "в пределах двух высот строки",
            abs(menuTop - pressY) <= 2 * rowHeight
        )
    }

    /**
     * Spec «Дополнительный вес в строке записи»: запись с весом 5.0
     * показывает вторую строку — метку «Дополнительный вес» слева и
     * значение «5 кг» справа (целое — без дробной части).
     */
    @Test
    fun row_when_weight_then_shows_weight_line() {
        // Given — запись с доп. весом 5.0 кг
        setContent(success(listOf(repsItem.copy(weightKg = 5.0))))

        // Then — метка строки веса отображается
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_weight_label))
            .assertIsDisplayed()

        // Then — значение «5 кг» (целое, без дробной части)
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_weight_value, "5"))
            .assertIsDisplayed()
    }

    /**
     * Spec «Нулевой или отсутствующий вес скрывает строку веса»:
     * записи с `weightKg = null` и `weightKg = 0.0` не показывают
     * строку веса — вид строки как до изменения.
     */
    @Test
    fun row_when_no_weight_then_hides_weight_line() {
        // Given — записи без веса (null) и с нулевым весом (0.0)
        setContent(
            success(
                listOf(
                    repsItem.copy(weightKg = null),
                    timeItem.copy(id = 3L, weightKg = 0.0)
                )
            )
        )

        // Then — строки списка отображаются
        composeTestRule.onNodeWithText(repsItem.exerciseName).assertIsDisplayed()
        composeTestRule.onNodeWithText(timeItem.exerciseName).assertIsDisplayed()

        // Then — метки и значения строки веса нет
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_list_weight_label))
            .assertCountEquals(0)
        composeTestRule
            .onAllNodesWithText(context.getString(R.string.entry_list_weight_value, "0"))
            .assertCountEquals(0)
    }

    /**
     * Spec «Комментарий в строке записи» (mainscreen-itemrow-comment):
     * запись с непустым комментарием показывает его текст отдельной
     * строкой после блока веса.
     */
    @Test
    fun row_when_comment_then_shows_comment_text() {
        // Given — запись с комментарием
        setContent(success(listOf(repsItem.copy(comment = "сразу после сна"))))

        // Then — текст комментария отображается
        composeTestRule
            .onNodeWithText("сразу после сна")
            .assertIsDisplayed()
    }

    /**
     * Spec «Пустой комментарий не отображается»: `null` и blank («   »)
     * скрывают блок комментария — вид строки как до изменения, включая
     * Selected-семантику (accessibility не ломается).
     */
    @Test
    fun row_when_no_comment_then_hides_comment_line() {
        // Given — записи без комментария (null) и с blank («   »)
        setContent(
            success(
                listOf(
                    repsItem.copy(comment = null),
                    timeItem.copy(id = 3L, comment = "   ")
                )
            )
        )

        // Then — строки списка отображаются
        composeTestRule.onNodeWithText(repsItem.exerciseName).assertIsDisplayed()
        composeTestRule.onNodeWithText(timeItem.exerciseName).assertIsDisplayed()

        // Then — блока комментария нет: blank-текст не отрисован
        composeTestRule
            .onAllNodesWithText("   ")
            .assertCountEquals(0)

        // Then — Selected-семантика обеих строк доступна и false
        composeTestRule
            .onNodeWithText(repsItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )
        composeTestRule
            .onNodeWithText(timeItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )
    }

    /**
     * Строка записи визуально выделяется, пока открыто контекстное меню
     * (design Decision 5, обновлённая часть про `surfaceVariant`), и
     * выделение снимается при закрытии меню. Источник истины —
     * семантика `SemanticsProperties.Selected` (стандартный канал
     * accessibility Compose).
     */
    @Test
    fun content_long_press_then_row_selected_semantic_is_true_then_dismiss_restores_false() {
        // Given — две записи и локальный `contextMenu`, как в реальном
        // `MainScreen`: VM-обёртка управляет состоянием, но проверяем
        // сам `MainScreenContent` с пробрасыванием тестового state.
        composeTestRule.setContent {
            var menu by remember { mutableStateOf<ContextMenuState?>(null) }
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = success(listOf(repsItem, timeItem)),
                        contextMenu = menu,
                        onAddEntryClick = {},
                        onContextMenuItemChange = { menu = it },
                        // «Удалить» в меню → запрос удаления, который
                        // сразу сбрасывает меню (имитация VM-обёртки:
                        // в реальности `MainScreen` дополнительно ставит
                        // `pendingDeleteId`, но это уже не зона проверки
                        // семантики выделения).
                        onRequestDelete = { menu = null },
                        onConfirmDelete = {},
                        onCancelDelete = {}
                    )
            )
        }

        // Then — изначально обе строки не выделены
        composeTestRule
            .onNodeWithText(repsItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )
        composeTestRule
            .onNodeWithText(timeItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )

        // When — long-press по первой строке
        composeTestRule
            .onNodeWithText(repsItem.exerciseName)
            .performTouchInput { longClick() }
        composeTestRule.waitForIdle()

        // Then — первая строка выделена, вторая — нет
        composeTestRule
            .onNodeWithText(repsItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, true)
            )
        composeTestRule
            .onNodeWithText(timeItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )

        // When — закрытие меню выбором пункта «Удалить»
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_delete))
            .assertExists()
            .performClick()
        composeTestRule.waitForIdle()

        // Then — обе строки снова не выделены (даже если дальше открылся
        // алерт, семантика выделения строки снимается при скрытии меню)
        composeTestRule
            .onNodeWithText(repsItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )
        composeTestRule
            .onNodeWithText(timeItem.exerciseName)
            .assert(
                SemanticsMatcher.expectValue(SemanticsProperties.Selected, false)
            )
    }

    /**
     * Спец «Длинное нажатие открывает контекстное меню» (entry-edit-mode,
     * workout-detail-view): меню содержит три пункта — «Открыть» выше
     * «Изменить» выше «Удалить».
     */
    @Test
    fun content_long_press_then_menu_shows_view_edit_delete_items_in_order() {
        // Given — экран с одной записью и локальным состоянием меню
        composeTestRule.setContent {
            var menu by remember { mutableStateOf<ContextMenuState?>(null) }
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = success(listOf(repsItem)),
                        contextMenu = menu,
                        onAddEntryClick = {},
                        onContextMenuItemChange = { menu = it },
                        onRequestDelete = { menu = null },
                        onConfirmDelete = {},
                        onCancelDelete = {}
                    )
            )
        }

        // When — long-press по строке
        composeTestRule
            .onNodeWithText(repsItem.exerciseName)
            .performTouchInput { longClick() }
        composeTestRule.waitForIdle()

        // Then — все три пункта в меню
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_view))
            .assertExists()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_edit))
            .assertExists()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_delete))
            .assertExists()

        // Then — порядок сверху вниз: «Открыть», «Изменить», «Удалить»
        assertDisplayedAbove(
            higher = context.getString(R.string.entry_list_menu_view),
            lower = context.getString(R.string.entry_list_menu_edit)
        )
        assertDisplayedAbove(
            higher = context.getString(R.string.entry_list_menu_edit),
            lower = context.getString(R.string.entry_list_menu_delete)
        )
    }

    /**
     * Accessibility-канал long-press (accessibility-semantics-fixes):
     * строка предоставляет custom-действие с локализованным лейблом
     * `a11y_open_menu`; выполнение действия открывает то же
     * контекстное меню «Открыть»/«Изменить»/«Удалить», что long-press.
     */
    @Test
    fun row_when_a11y_action_invoked_then_opens_context_menu() {
        // Given — экран с одной записью и локальным состоянием меню
        var menuChanges = 0
        composeTestRule.setContent {
            var menu by remember { mutableStateOf<ContextMenuState?>(null) }
            MainScreenContent(
                state =
                    MainScreenState(
                        uiState = success(listOf(repsItem)),
                        contextMenu = menu,
                        onAddEntryClick = {},
                        onContextMenuItemChange = {
                            menuChanges++
                            menu = it
                        },
                        onRequestDelete = { menu = null },
                        onConfirmDelete = {},
                        onCancelDelete = {}
                    )
            )
        }

        // When — поиск custom-действия «Открыть меню» на строке
        val rowNode =
            composeTestRule
                .onNodeWithText(repsItem.exerciseName)
                .fetchSemanticsNode()
        val openMenuAction =
            rowNode
                .config
                .getOrNull(SemanticsActions.CustomActions)
                ?.firstOrNull { it.label == context.getString(R.string.a11y_open_menu) }
        assertNotNull(
            "Строка записи должна предоставлять custom-действие «Открыть меню»",
            openMenuAction
        )

        // When — выполнение действия (как из меню действий TalkBack)
        checkNotNull(openMenuAction).action.invoke()
        composeTestRule.waitForIdle()

        // Then — меню открыто: все три пункта на месте, колбэк вызван
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_view))
            .assertExists()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_edit))
            .assertExists()
        composeTestRule
            .onNodeWithText(context.getString(R.string.entry_list_menu_delete))
            .assertExists()
        assertEquals(
            "onContextMenuItemChange должен быть вызван один раз",
            1,
            menuChanges
        )
    }

    /**
     * Spec «Иконка упражнения в строке записи», сценарий «Запись
     * упражнения с назначенной иконкой» (exercise-icon-display): запись
     * с известным номером иконки показывает иконку слева от названия;
     * запись с `iconNumber = null` — без иконки (место не резервируется).
     */
    @Test
    fun row_when_icon_assigned_then_shows_icon_left_of_name_and_null_shows_none() {
        // Given — подтягивания с назначенной иконкой и планка без иконки
        setContent(
            success(
                listOf(
                    repsItem.copy(iconNumber = ExerciseIcons.PULLUPS),
                    timeItem
                )
            )
        )

        // Then — ровно одна иконка на экране: строка с `iconNumber = null`
        // рендерится без узла иконки
        composeTestRule
            .onAllNodesWithTag(EXERCISE_ICON_TEST_TAG, useUnmergedTree = true)
            .assertCountEquals(1)

        // Then — иконка левее названия своей строки: оба узла берём из
        // unmerged-дерева — в merged-дереве текст слит со строкой и его
        // границы совпадают со всей строкой
        val iconLeft =
            composeTestRule
                .onAllNodesWithTag(EXERCISE_ICON_TEST_TAG, useUnmergedTree = true)[0]
                .fetchSemanticsNode()
                .boundsInRoot.left
        val nameLeft =
            composeTestRule
                .onNodeWithText(repsItem.exerciseName, useUnmergedTree = true)
                .fetchSemanticsNode()
                .boundsInRoot.left
        assertTrue(
            "Иконка должна отображаться слева от названия упражнения",
            iconLeft < nameLeft
        )

        // Then — обе строки отображаются (значение не смещено с экрана)
        composeTestRule.onNodeWithText(repsItem.exerciseName).assertIsDisplayed()
        composeTestRule.onNodeWithText(timeItem.exerciseName).assertIsDisplayed()
    }

    /**
     * Сценарий «Неизвестный номер иконки» (exercise-icon-display):
     * `iconNumber` вне таблицы (например, значение из старого бэкапа) —
     * иконка не отображается, приложение не падает и не показывает
     * заглушку.
     */
    @Test
    fun row_when_icon_number_unknown_then_shows_no_icon_without_crash() {
        // Given — номера вне таблицы иконок (99 — за пределами 1..19,
        // 0 — валидно различимое «не-иконка» в слое данных)
        setContent(
            success(
                listOf(
                    repsItem.copy(iconNumber = UNKNOWN_ICON_NUMBER),
                    timeItem.copy(iconNumber = 0)
                )
            )
        )

        // Then — иконок нет, строки на месте
        composeTestRule
            .onAllNodesWithTag(EXERCISE_ICON_TEST_TAG, useUnmergedTree = true)
            .assertCountEquals(0)
        composeTestRule.onNodeWithText(repsItem.exerciseName).assertIsDisplayed()
        composeTestRule.onNodeWithText(timeItem.exerciseName).assertIsDisplayed()
    }

    /**
     * Сценарий «Тёмная тема использует тёмный вариант»
     * (exercise-icon-display): при тёмной теме системы иконка рисуется
     * тёмным вариантом ресурса. Варианты пары инвертированы по яркости
     * (светлый ~ #434343, тёмный ~ #DCDCDC), поэтому в тёмной теме
     * «чернила» светлые, а в светлой — тёмные. Два теста вместо одного
     * с двойным `setContent`: sealed-правило Compose v2 запрещает
     * второй `setContent` в одном тесте.
     */
    @Test
    fun row_when_dark_theme_then_icon_uses_dark_variant() {
        // Given/When — запись подтягиваний с иконкой при тёмной теме
        showScreenWithNightMode(nightModeYes = true)
        val luminance = capturedIconGlyphLuminance()

        // Then — «чернила» светлые (тёмный вариант ресурса)
        assertTrue(
            "При тёмной теме иконка должна рисоваться тёмным (осветлённым) " +
                "вариантом: средняя яркость чернил $luminance должна быть " +
                "не меньше $DARK_VARIANT_MIN_LUMINANCE",
            luminance >= DARK_VARIANT_MIN_LUMINANCE
        )
    }

    /** Светлая тема — светлый вариант ресурса (тёмные «чернила»). */
    @Test
    fun row_when_light_theme_then_icon_uses_light_variant() {
        // Given/When — та же запись при светлой теме
        showScreenWithNightMode(nightModeYes = false)
        val luminance = capturedIconGlyphLuminance()

        // Then — «чернила» тёмные (светлый вариант ресурса)
        assertTrue(
            "При светлой теме иконка должна рисоваться светлым вариантом: " +
                "средняя яркость чернил $luminance должна быть " +
                "не больше $LIGHT_VARIANT_MAX_LUMINANCE",
            luminance <= LIGHT_VARIANT_MAX_LUMINANCE
        )
    }

    /** Рендер списка с одной записью в заданном режиме темы системы. */
    private fun showScreenWithNightMode(nightModeYes: Boolean) {
        composeTestRule.setContent {
            val configuration = Configuration(context.resources.configuration)
            // Бит night mode выставляется явно в ОБЕИХ ветках: иначе
            // «светлая» ветка наследует uiMode эмулятора и тест
            // детерминированно падает на устройстве с тёмной темой
            configuration.uiMode =
                (configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                if (nightModeYes) {
                    Configuration.UI_MODE_NIGHT_YES
                } else {
                    Configuration.UI_MODE_NIGHT_NO
                }
            CompositionLocalProvider(LocalConfiguration provides configuration) {
                JetpackMyWorkoutsTheme {
                    MainScreenContent(
                        state =
                            MainScreenState(
                                uiState =
                                    success(
                                        listOf(
                                            repsItem.copy(iconNumber = ExerciseIcons.PULLUPS)
                                        )
                                    ),
                                onAddEntryClick = {},
                                onRequestDelete = {},
                                onContextMenuItemChange = {},
                                onConfirmDelete = {},
                                onCancelDelete = {}
                            )
                    )
                }
            }
        }
        composeTestRule.waitForIdle()
    }

    /**
     * Средняя яркость «чернил» захваченной иконки: пикселей, отличных
     * от фона по яркости больше порога. Иконки — монохромные векторы
     * с инвертированной яркостью пары (светлый вариант ~ #434343,
     * тёмный ~ #DCDCDC), фон строки — `colorScheme.surface`.
     */
    private fun capturedIconGlyphLuminance(): Double {
        val bitmap =
            composeTestRule
                .onAllNodesWithTag(EXERCISE_ICON_TEST_TAG, useUnmergedTree = true)[0]
                .captureToImage()
        val pixels = bitmap.toPixelArray()

        fun luminance(pixel: Int): Double =
            (
                0.299 * (pixel shr 16 and 0xFF) +
                    0.587 * (pixel shr 8 and 0xFF) +
                    0.114 * (pixel and 0xFF)
            ) / 255.0

        val backgroundLuminance = luminance(pixels.first())
        var sum = 0.0
        var count = 0
        for (pixel in pixels) {
            if (abs(luminance(pixel) - backgroundLuminance) > GLYPH_LUMINANCE_THRESHOLD) {
                sum += luminance(pixel)
                count++
            }
        }
        check(count > 0) { "В захваченном битмапе иконки должны быть пиксели рисунка" }
        return sum / count
    }

    /** ARGB-пиксели захваченного битмапа построчно. */
    private fun ImageBitmap.toPixelArray(): IntArray {
        val pixels = IntArray(width * height)
        asAndroidBitmap().getPixels(pixels, 0, width, 0, 0, width, height)
        return pixels
    }

    /**
     * Метка [higher] визуально выше [lower] — порядок пунктов меню
     * (образец — `assertDisplayedAbove` в `EntryCreateScreenTest`).
     */
    private fun assertDisplayedAbove(
        higher: String,
        lower: String
    ) {
        val higherTop =
            composeTestRule
                .onNodeWithText(higher)
                .fetchSemanticsNode()
                .boundsInRoot.top
        val lowerTop =
            composeTestRule
                .onNodeWithText(lower)
                .fetchSemanticsNode()
                .boundsInRoot.top
        assertTrue("«$higher» должен быть выше «$lower»", higherTop < lowerTop)
    }

    private companion object {
        /** Номер иконки вне таблицы `ExerciseIcons` (1..19). */
        const val UNKNOWN_ICON_NUMBER = 99

        /** Порог отличия пикселя «чернил» от фона по яркости (0..1). */
        const val GLYPH_LUMINANCE_THRESHOLD = 0.5

        /** Граница яркости «чернил» между вариантами пары (0..1). */
        const val DARK_VARIANT_MIN_LUMINANCE = 0.5
        const val LIGHT_VARIANT_MAX_LUMINANCE = 0.5
    }
}
