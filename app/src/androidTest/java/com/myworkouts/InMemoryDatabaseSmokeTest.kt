package com.myworkouts

import android.content.Context
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.myworkouts.data.db.WorkoutDatabase
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.rules.TestRule
import org.junit.runner.RunWith
import org.junit.runners.model.Statement
import java.io.File

/**
 * TDD-гвард переключения androidTest полного стека на in-memory БД
 * приложения (in-memory-ui-tests, tasks 1.1, design D8): после запуска
 * MainActivity и загрузки главного экрана файл
 * [WorkoutDatabase.DATABASE_NAME] не существует на диске — БД приложения
 * открыта в памяти.
 *
 * Гвард расширен на DataStore (hermetic-datastore-tests, tasks 1.1,
 * design D4): после запуска MainActivity, загрузки главного экрана и
 * записи в стор настроек production-файл настроек
 * `datastore/appearance_prefs.preferences_pb` в `filesDir` не существует
 * — стор настроек пишет temp-файлы прогона. Запись обязательна: только
 * чтение файл не создаёт (datastore 1.3.0 пишет лишь при изменившемся
 * значении), поэтому одного запуска Activity (тема и динамические цвета
 * читаются из dataStore уже в композиции `setContent` `MainActivity`)
 * для красного мало — без записи гвард зелёный и на production-пути.
 * На production-пути (код до секции 2) файл создаёт запись теста —
 * красное (TDD), на temp-пути — нет. Тот же прямой гвард — для
 * счётчиков ревью (tasks 1.3): запись `incrementCreatedEntriesCount`
 * и ассерт на `datastore/review_counters.preferences_pb`; на
 * production-пути этот ассерт недостижим — prefs-ассерт настроек
 * падает раньше (JUnit останавливается на первом упавшем ассерте),
 * осознанно. После ассерта счётчики сбрасываются `reset()` — счётчики
 * прогона остаются нулевыми. Загрузка главного экрана от DataStore не
 * зависит — `MainUiState.Success` гарантирует лишь открытие БД.
 * Гвард по обоим хранилищам файловый: безусловных ассертов флага/property
 * нет (аномалия ART API 36, см. ниже).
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
 * То же внешнее правило (до compose-правила) удаляет остаточные файлы
 * настроек прошлых прогонов — только обычные файлы верхнего уровня
 * production-каталога `filesDir/datastore`
 * (`listFiles().filter { isFile }`, hermetic-datastore-tests, design
 * D3), без рекурсии: в подкаталогах живут сторы SDK
 * (`firebaseSessions` у Firebase Sessions), после удаления их
 * lock-файл не пересоздаётся и каждая операция падает с ENOENT;
 * каталоги верхнего уровня не удаляются вовсе. Чистая файловая
 * операция без касания репозитория/DAO, поэтому без ветвления по
 * флагу раннера; файл
 * настроек на production-пути создаёт запись теста — красный по
 * prefs-ассерту детерминирован.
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
 * вне `make test-one`: тот всегда идёт с `MyWorkoutsTestRunner`
 * (`testInstrumentationRunner` в `defaultConfig`, `app/build.gradle.kts`).
 * В полной сюите без orchestrator возможен ложный
 * зелёный: отработавшие алфавитно раньше классы (`Entry*`) держат
 * открытый fd файловой БД — главный файл после `deleteDatabase` не
 * пересоздаётся, и если промежуточные тесты удалили из неё записи,
 * заглушка рендерится и ассерт по файлу проходит. Безусловный ассерт
 * флага раннера (`useInMemoryDatabase` до `waitUntil`) планировался
 * как фикс — на emulator API 36 воспроизводится аномалия исполняющей
 * среды: чтение флага в логе возвращает true, ассерт с ним же падает
 * (байткод корректен, [assertFalse] получает true) — оставлен файловый
 * гвард, безусловный вариант отложен до уточнения причины. Для
 * расширения на DataStore (design D4) вывод тот же: безусловных ассертов
 * не вводить ни для флага раннера, ни для property тестового флага
 * DataStore (`System.getProperty`, design D1) — гвард остаётся
 * файловым по обоим хранилищам.
 */
@RunWith(AndroidJUnit4::class)
class InMemoryDatabaseSmokeTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext

    private val composeTestRule = createAndroidComposeRule<MainActivity>()

    /** Сбрасывает данные общего репозитория (только под тестовым раннером),
     * удаляет остаточный файл БД и обычные файлы верхнего уровня
     * production-каталога DataStore `filesDir/datastore` (без ветвления
     * по флагу и без рекурсии, design D3 hermetic-datastore-tests)
     * до запуска Activity (design D8). */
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
                    // Только обычные файлы, без ветвления по флагу и без
                    // рекурсии — причины в KDoc класса (design D3)
                    File(context.filesDir, "datastore").listFiles()?.filter { it.isFile }?.forEach { it.delete() }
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

        // When — реальная запись в стор настроек: только чтение файл не
        // создаёт (datastore 1.3.0 пишет лишь при изменившемся значении),
        // поэтому без записи ассерт ниже зелёный и на production-пути
        val application = context.applicationContext as MyWorkoutsApplication
        runBlocking {
            application.dataStore.setUseDynamicColors(
                !application.dataStore.useDynamicColors.first()
            )
        }

        // And — production-файл настроек DataStore отсутствует (после
        // ассерта БД: JUnit падает на первом упавшем ассерте)
        assertFalse(
            "Файл настроек DataStore не должен создаваться в production-каталоге: " +
                "androidTest работают на temp-файлах DataStore",
            File(context.filesDir, "datastore/appearance_prefs.preferences_pb").exists()
        )

        // And — прямой гвард счётчиков ревью: реальная запись в стор
        // счётчиков (только чтение файл не создаёт — причина та же)
        runBlocking {
            application.reviewCountersDataStore.incrementCreatedEntriesCount()
        }

        // And — production-файл счётчиков ревью DataStore отсутствует;
        // на production-пути ассерт недостижим — prefs-ассерт настроек
        // падает раньше, осознанно (design D4 hermetic-datastore-tests)
        assertFalse(
            "Файл счётчиков ревью DataStore не должен создаваться в production-каталоге: " +
                "androidTest работают на temp-файлах DataStore",
            File(context.filesDir, "datastore/review_counters.preferences_pb").exists()
        )

        // Счётчики прогона остаются нулевыми — сброс после ассерта
        runBlocking { application.reviewCountersDataStore.reset() }
    }

    private companion object {
        /** Таймаут ожидания загрузки главного экрана. */
        const val WAIT_TIMEOUT: Long = 10_000L
    }
}
