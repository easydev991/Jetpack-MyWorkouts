# Activity integration — тесты с реальной MainActivity

Интеграционные UI-тесты запускают реальную `MainActivity` и полный
стек: Activity + Compose + ViewModel + manual DI. БД приложения в
прогоне — **in-memory**: кастомный `MyWorkoutsTestRunner` до
`Application.onCreate` ставит `useInMemoryDatabase`, lazy `database`
ветвится на `WorkoutDatabaseFactory.createInMemory` (тот же
seedCallback со стандартным набором). Preferences-DataStore обоих
сторов (`appearance_prefs`, `review_counters`) в прогоне — тоже
temp-файлы (`cacheDir/datastore-test-<UUID>/` под property
`myworkouts.testDatastore`), production-файлы `filesDir/datastore/`
не создаются. Тесты не зависят от состояния БД
эмулятора и не оставляют данных в production-БД; гвард переключения —
`InMemoryDatabaseSmokeTest` (файл БД и production-файлы сторов
отсутствуют при запущенной Activity).

Таких тестов в проекте тринадцать:
`EntryListLiveUpdateIntegrationTest`, `ExerciseCreateLiveUpdateIntegrationTest`,
`LauncherShortcutTest`, `EntryDetailScreenTest`,
`ExerciseDetailScreenTest`, `ExerciseDetailTapNavigationTest`,
`ExercisePickerScreenTest`, `ExercisesCategoriesTabRecreateTest`,
`ExercisesCategoriesTabTest`, `MainScreenDetailCardRecreateTest`,
`MainScreenSectionsTest`, `MemoryLeakRegressionTest`, `RootScreenTest`.
Канонический разбор ниже — `ExerciseCreateLiveUpdateIntegrationTest`
(см.
`app/src/androidTest/java/com/myworkouts/ExerciseCreateLiveUpdateIntegrationTest.kt`).
Сив — только через process-singleton репозитория процесса
`(context.applicationContext as MyWorkoutsApplication).repository`;
вторые файловые инстансы БД (`Room.databaseBuilder` с именем БД
приложения) в full-stack тестах запрещены — с in-memory БД приложения
второй файловый инстанс невидим, вставки молча теряются.

Большинство остальных интеграционных сценариев (навигация, секции,
поиск,
long-press → меню, диалоги, формы) покрываются **компонентными**
тестами — `createComposeRule()` (или
`createAndroidComposeRule(ComponentActivity)` для window-host
`DropdownMenu`) + реальный `NavHost`-harness или реальная ViewModel
поверх Room in-memory
(см. `references/component-testing.md` →
«Тест с реальной ViewModel поверх Room in-memory»).

## Когда реальная MainActivity оправдана

Когда воспроизводится продакшен-DI целиком — например,
проверка, что `WhileSubscribed(5000)` в `stateIn` не теряет
invalidation при паузе > таймаута. Реактивность обеспечивается одним
`InvalidationTracker` общего in-memory инстанса: вставки через
`app.repository` видны спискам без перезапуска Activity.

## Скелет (канонический пример — ExerciseCreateLiveUpdateIntegrationTest)

```kotlin
@RunWith(AndroidJUnit4::class)
class ExerciseCreateLiveUpdateIntegrationTest {
    companion object {
        @JvmField
        @ClassRule
        val timeoutRule = SubscriptionTimeoutRule()
    }

    @get:Rule
    val composeTestRule = createAndroidComposeRule<MainActivity>()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    // Уникальное имя на прогон — вставки предыдущих прогонов не
    // маскируют замороженный список, если `WhileSubscribed` не доставил
    // invalidation.
    private val exerciseName = "Отжимания Int-${System.currentTimeMillis() % 100_000L}"

    @Test
    fun app_whenReturnedToCatalogAfterInsert_thenShowsNewExercise() {
        // Given — приложение запущено
        composeTestRule.waitForIdle()

        // Включаем вкладку «Упражнения», если она скрыта
        composeTestRule
            .onNodeWithText(context.getString(R.string.more_title))
            .performClick()
        composeTestRule.waitForIdle()
        // ... клик по переключателю вкладки ...

        // Каталог открыт
        composeTestRule
            .onNodeWithText(context.getString(R.string.exercises_title))
            .performClick()
        composeTestRule.waitForIdle()

        // When — уходим на форму создания, ждём > пониженного rule'ом
        // таймаута подписки (100 мс), вставляем упражнение в файловую БД
        // приложения, возвращаемся системным back
        composeTestRule
            .onNodeWithContentDescription(context.getString(R.string.exercises_add_exercise))
            .performClick()
        composeTestRule.waitForIdle()
        runBlocking { delay(300L) }
        insertExerciseIntoAppDatabase()

        composeTestRule.runOnIdle {
            composeTestRule.activityRule.scenario.onActivity { activity ->
                activity.onBackPressedDispatcher.onBackPressed()
            }
        }

        // Then — каталог показывает новое упражнение без перезапуска
        // exerciseName = "Отжимания Int-${System.currentTimeMillis() % 100_000L}"
        // — то же имя, что вставляется в insertExerciseIntoAppDatabase()
        composeTestRule
            .onNode(hasScrollAction())
            .performScrollToNode(hasText(exerciseName))
        composeTestRule.onNodeWithText(exerciseName).assertIsDisplayed()
    }

    /** Вставка в in-memory БД приложения через process-singleton. */
    private fun insertExerciseIntoAppDatabase() {
        val repository =
            (context.applicationContext as MyWorkoutsApplication).repository
        runBlocking {
            repository.addExercise(
                Exercise(
                    id = 0L,
                    name = exerciseName,
                    category = ExerciseCategory.PUSH,
                    isCustom = true,
                    comment = null,
                    createdAt = System.currentTimeMillis(),
                    measuredBy = ExerciseMeasuredBy.REPS
                )
            )
        }
    }
}
```

Ключевое:
- `createAndroidComposeRule<MainActivity>()` — реальная Activity
- БД приложения в прогоне — in-memory (`MyWorkoutsTestRunner` ставит
  флаг до `Application.onCreate`)
- DataStore обоих сторов (`appearance_prefs`, `review_counters`) в
  прогоне — temp-файлы `cacheDir/datastore-test-<UUID>/` под property
  `myworkouts.testDatastore`; production-файлы `filesDir/datastore/`
  не создаются (гвард `InMemoryDatabaseSmokeTest` проверяет и их
  отсутствие)
- Вставка идёт через process-singleton `app.repository` — тот же
  инстанс, что читает UI: один `InvalidationTracker` доставляет
  обновление списка без перезапуска Activity; вторые файловые
  инстансы (`Room.databaseBuilder` с именем БД приложения)
  запрещены — с in-memory БД они невидимы, вставки теряются
- Имя упражнения уникально на прогон (метка времени) — вставки
  предыдущих прогонов не маскируют замороженный список
- Пауза `delay(300L)` — часть сценария, не ожидание UI: rule
  `SubscriptionTimeoutRule` понижает таймаут подписки до 100 мс,
  пауза выходит за его пределы (в проде окно — `WhileSubscribed(5000)`)
- Тест быстрый: пауза 300 мс вместо пятисекундного ожидания
  продового таймаута

Проверка взаимного расположения элементов (`boundsInRoot`, sticky-заголовки,
сортировка секций) — в `references/compose-selectors.md` → «Проверка
позиции нод (boundsInRoot)».

## Известный флейк: `SQLiteException: no such table` в production-БД

В отличие от in-memory-тестов, эти пять зависят от состояния данных
приложения на AVD. Диагноз:

- падают **только** они (остальные ~350 — Room in-memory, зелёные);
- стек — `SQLiteException: no such table: exercises/exercise_entries`;

причина — застойный/повреждённый файл `workout_database` в данных
приложения (например, AVD используется и генерацией скриншотов с
демо-данными). Лечение — переустановка приложения:

```bash
adb uninstall com.myworkouts   # AGP обычно снимает APK после прогона:
                               # pm list packages без myworkouts — не поломка
```

затем точечный перегон упавших классов (см. `running-tests.md` →
«Один класс») и полный `make android-test`. Проверенный кейс
(2026-10-25): 3 таких теста падали на AVD «RuStore-Screenshots»,
после переустановки — зелёные.

Укрепление при повторении: `@Before` с
`runCatching { context.deleteDatabase(WorkoutDatabase.DATABASE_NAME) }`
в классе — процесс теста удаляет старый файл до первого обращения к
`by lazy`-репозиторию, БД пересоздаётся с предзаполнением. DI-корень
не переписывается; добавлять по факту повторения, не профилактически.
