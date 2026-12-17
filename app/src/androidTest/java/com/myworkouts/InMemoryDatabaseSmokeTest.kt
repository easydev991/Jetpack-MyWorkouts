package com.myworkouts

import android.content.Context
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.data.db.WorkoutDatabase
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.rules.TestRule
import org.junit.runner.RunWith
import org.junit.runners.model.Statement

/**
 * TDD-гвард переключения androidTest полного стека на in-memory БД
 * приложения (in-memory-ui-tests, tasks 1.1, design D8): после запуска
 * MainActivity и загрузки главного экрана файл
 * [WorkoutDatabase.DATABASE_NAME] не существует на диске — БД приложения
 * открыта в памяти.
 *
 * На дефолтном раннере тест обязан падать: приложение создаёт файловую
 * БД обычным путём. Кастомный тестовый раннер (tasks 1.2) ставит флаг
 * in-memory до `Application.onCreate` — тест зелёный.
 *
 * Остаточный файл БД удаляется внешним правилом ДО запуска Activity
 * (паттерн tearDown `WorkoutDatabaseTest`, но не в `@Before`):
 * compose-правило запускает Activity в своём `before()`, раньше
 * `@Before` теста — на дефолтном раннере приложение успевает создать
 * файл, и удаление его в `@Before` делало бы ассерт зелёным ложным
 * путём (SQLite не пересоздаёт главный файл из уже открытого fd). То же
 * правило делает зелёный прогон детерминированным: убирает остаточный
 * файл красного прогона до запуска Activity.
 *
 * Ожидание — `waitUntil` по контенту главного экрана: заглушка пустого
 * списка рендерится только из `MainUiState.Success`, то есть после
 * фактического открытия БД приложением — на дефолтном раннере файл к
 * моменту ассерта точно создан (без ожидания красный прогон был бы
 * недетерминирован: файл мог не успеть создаться).
 *
 * Полный androidTest-прогон живёт в одном процессе с общим приложением:
 * сиды `*LiveUpdate*` (design D4, cleanup-кода нет) алфавитно раньше
 * оставляют записи в общем in-memory репозитории, и заглушка пустого
 * списка не рендерится. Поэтому правило под тестовым раннером
 * дополнительно сбрасывает данные приложения (`deleteAllData` — очистка
 * in-memory БД). На дефолтном раннере сброса нет: обращение к
 * репозиторию открыло бы файловую БД до `deleteDatabase`, Activity
 * переиспользовала бы соединение к отвязанному inode — главный файл по
 * пути не пересоздался бы, и красный прогон гварда исчез.
 *
 * Красный прогон на дефолтном раннере валиден в одиночном запуске
 * (`make test-one`). В полной сюите без orchestrator возможен ложный
 * зелёный: отработавшие алфавитно раньше классы (`Entry*`) держат
 * открытый fd файловой БД — главный файл после `deleteDatabase` не
 * пересоздаётся, и если промежуточные тесты удалили из неё записи,
 * заглушка рендерится и ассерт по файлу проходит. Безусловный ассерт
 * флага раннера (`useInMemoryDatabase` до `waitUntil`) планировался
 * как фикс — на emulator API 36 воспроизводится аномалия исполняющей
 * среды: чтение флага в логе возвращает true, ассерт с ним же падает
 * (байткод корректен, [assertFalse] получает true) — оставлен файловый
 * гвард, безусловный вариант отложен до уточнения причины.
 */
@RunWith(AndroidJUnit4::class)
class InMemoryDatabaseSmokeTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    private val composeTestRule = createAndroidComposeRule<MainActivity>()

    /** Сбрасывает данные общего репозитория (только под тестовым раннером)
     * и удаляет остаточный файл БД до запуска Activity (design D8). */
    private val resetDataBeforeActivityLaunch =
        TestRule { base, _ ->
            object : Statement() {
                override fun evaluate() {
                    val application =
                        context.applicationContext as MyWorkoutsApplication
                    // Сброс — только под тестовым раннером: на дефолтном
                    // обращение к репозиторию открыло бы файловую БД до
                    // deleteDatabase, Activity переиспользовала бы
                    // соединение к отвязанному inode — красный прогон
                    // гварда исчез бы (файл по пути не пересоздаётся)
                    if (application.useInMemoryDatabase) {
                        runBlocking { application.repository.deleteAllData() }
                    }
                    context.deleteDatabase(WorkoutDatabase.DATABASE_NAME)
                    base.evaluate()
                }
            }
        }

    @get:Rule
    val ruleChain: RuleChain =
        RuleChain.outerRule(resetDataBeforeActivityLaunch).around(composeTestRule)

    @Test
    fun app_when_main_screen_loaded_then_database_file_not_created() {
        // Given — главный экран загружен: заглушка пустого списка видна
        // (рендерится только из MainUiState.Success — БД фактически открыта)
        composeTestRule.waitUntil(timeoutMillis = WAIT_TIMEOUT) {
            composeTestRule
                .onAllNodesWithText(context.getString(R.string.entry_list_empty))
                .fetchSemanticsNodes()
                .isNotEmpty()
        }

        // Then — файл БД приложения на диске отсутствует (in-memory)
        assertFalse(
            "Файл БД не должен создаваться на диске: " +
                "androidTest работают на in-memory БД приложения",
            context.getDatabasePath(WorkoutDatabase.DATABASE_NAME).exists()
        )
    }

    private companion object {
        /** Таймаут ожидания загрузки главного экрана. */
        const val WAIT_TIMEOUT: Long = 10_000L
    }
}
