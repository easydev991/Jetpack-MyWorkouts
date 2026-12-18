---
name: kotlin-ui-testing
description: >
  Экспертное руководство по инструментированным (androidTest) тестам
  в Android-проекте Jetpack-MyWorkouts: JUnit 4, Compose Testing
  (createComposeRule / createAndroidComposeRule), Room in-memory,
  реальные классы (WorkoutDatabase, RoomWorkoutDataRepository),
  запуск через make android-test; скриншот-сценарии :screenshot-tests —
  через make screenshots{,-ru,-en}. Использовать при написании новых
  UI- и интеграционных тестов, отладке flaky androidTest и
  улучшении покрытия.
---

# Kotlin UI Testing — kotlin-ui-testing skill

## Overview

Этот skill — для инструментированных тестов Jetpack-MyWorkouts из
`app/src/androidTest/`. Стек: **JUnit 4** (`org.junit.*`),
**Compose Testing** (`createComposeRule`, `createAndroidComposeRule`),
**Room in-memory**, **`kotlinx-coroutines-core`** (`runBlocking` —
транзитивно через Room/Compose). В `androidTest` нет ни
`kotlinx-coroutines-test`, ни Turbine (правило 13):
`kotlinx-coroutines-test` подключён только в unit-тестах
`app/src/test/` (`app/build.gradle.kts:128`).

Два типа тестов в `androidTest/` (различаются по правилу, а не по слою данных):

- **Компонентные UI-тесты** — `createComposeRule()` (v2 API,
  `androidx.compose.ui.test.junit4.v2`), без Activity. Внутри —
  изолированный Compose-компонент с готовым `*ScreenState` (без VM),
  экран с реальной ViewModel поверх Room in-memory +
  `NavHost`-harness, либо экран с реальной VM и фейк-репозиторием
  на `MutableStateFlow` без Room (`MainScreenSectionsTest`, см.
  `references/component-testing.md` → «Тест с фейковым репозиторием
  на MutableStateFlow»).
- **Интеграционные тесты** — `createAndroidComposeRule<MainActivity>()`
  (полный стек с реальной `MainActivity`): приложение в прогоне живёт
  на in-memory БД — `MyWorkoutsTestRunner` до `Application.onCreate`
  ставит `useInMemoryDatabase`, lazy `database` ветвится на
  `createInMemory`; гвард переключения — `InMemoryDatabaseSmokeTest`.
  Preferences-DataStore в прогоне тоже герметичен: оба стора
  (`appearance_prefs`, `review_counters`) живут на temp-файлах
  `cacheDir/datastore-test-<UUID>/` под property `myworkouts.testDatastore`,
  которое ставит тот же `MyWorkoutsTestRunner`; production-файлы
  `filesDir/datastore/*.preferences_pb` не создаются — тот же гвард
  проверяет и их отсутствие.
  Сид — только через process-singleton `app.repository`; вторые
  файловые инстансы БД (`Room.databaseBuilder` с именем БД приложения)
  в full-stack тестах запрещены. Room DAO/репозиторий без
  Compose-правила — `references/room-repository.md`; файловые
  data-layer фикстуры (`WorkoutDatabaseTest`, `MigrationTest`)
  намеренно проверяют файловый путь. Полный стек —
  `EntryListLiveUpdateIntegrationTest`,
  `ExerciseCreateLiveUpdateIntegrationTest`, `LauncherShortcutTest`,
  `EntryDetailScreenTest`, `ExerciseDetailScreenTest`,
  `ExerciseDetailTapNavigationTest`, `ExercisePickerScreenTest`,
  `ExercisesCategoriesTabRecreateTest`, `ExercisesCategoriesTabTest`,
  `MainScreenDetailCardRecreateTest`, `MainScreenSectionsTest`,
  `MemoryLeakRegressionTest`, `RootScreenTest`;
  кроме них, два компонентных
  теста живут на `ComponentActivity` (см. правило 2).

> Unit-тесты — это `app/src/test/` (JUnit 5, MockK). Их правила описаны
> в навыке `kotlin-testing`. Этот skill про `app/src/androidTest/`.

## Agent behavior contract (следуй этим правилам)

1. **JUnit 4 — фреймворк androidTest.** Импорты из `org.junit.*`:
   `@Test`, `@Before`, `@After`. JUnit 5
   (`org.junit.jupiter.api.*`) — только в unit-тестах `app/src/test/`.
   Все классы androidTest в проекте аннотированы
   `@RunWith(AndroidJUnit4::class)` (включая компонентные
   Compose-тесты). `@RunWith(Parameterized::class)` —
   параметризованные тесты (`AppearanceScreenTest`,
   `ExercisesDeleteFlowTest`).
2. **ComposeTestRule — v2 API (`androidx.compose.ui.test.junit4.v2`).**
   Компонентный тест — `createComposeRule()`; тест с реальной
   MainActivity — `createAndroidComposeRule<MainActivity>()`.
   Исключение: компонентный тест с `DropdownMenu` —
   `createAndroidComposeRule(ComponentActivity)` (меню нужен
   window-host; `MainScreenSectionsTest`, `MainScreenDetailCardTest`).
   Правило объявляется как `@get:Rule val composeTestRule = ...`.
3. **Имена тестов: без обратных кавычек, обязательные
   `when_` / `then_`.** Префикс-subject опционален, регистр сегментов
   не нормируется — в реальных тестах встречается и snake_case
   (`exercises_screen_when_empty_then_shows_empty_state`,
   `sections_when_scrolled_then_date_header_sticks_above_rows`), и
   смешанный camelCase-сегменты
   (`exercisesScreen_whenReturnedQuickly_afterInsert_thenShowsNewExercise`,
   `app_whenReturnedToCatalogAfterInsert_thenShowsNewExercise`,
   `row_long_press_when_standard_then_no_context_menu`). Главные
   маркеры смысла — `when_<условие>_then_<результат>`; префикс-subject
   ставится, если без него имя двусмысленно
   (`sections_…` от `rows_…` и т.п.).
4. **Given / When / Then в каждом тесте, где это осмыслено.**
   Разделяй тело комментариями `// Given`, `// When`, `// Then` — в
   тестах со сценарием (insert / navigate / perform action). В чисто
   рендер-тестах (готовый `*ScreenState`, нет действий) маркер
   `// When` опускается — остаются `// Given` и `// Then`.
5. **Никакого `!!`.** Даже в тестах. Используй `?.`, `?:`, `let`,
   `checkNotNull`, `assertNotNull(...)` перед доступом к полям.
6. **Сообщения `assert` — на русском.** По образцу существующих тестов:
   «Sticky-заголовок должен остаться у верхнего края над строкой секции».
7. **Строки UI — через ресурсы, не хардкод.** `context.getString(R.string.save)`
   вместо «Сохранить». `context` — из
   `InstrumentationRegistry.getInstrumentation().targetContext`
   или `ApplicationProvider.getApplicationContext()`.
8. **Компонентный тест изолирует зависимости.** `setContent`
   оборачивает компонент в `JetpackMyWorkoutsTheme` (если компонент
   зависит от темы). Для рендер-тестов передаётся готовый
   `*ScreenState` (`ExercisesScreenState`, `ExerciseCreateScreenState`)
   без ViewModel. Для тестов с VM — реальная `ViewModel` поверх
   Room in-memory.
9. **Интеграционный тест с данными — Room in-memory.**
   `Room.inMemoryDatabaseBuilder(...).allowMainThreadQueries().build()`,
   `@After` закрывает базу (`database.close()`), `@Before` —
   пересоздание (`clearAllTables()` не используется — каждый тест
   получает свежую БД). Вставка данных — через `runBlocking`.
10. **`waitForIdle()` после вставки данных в Compose-тестах.** Любой
    `runBlocking { ... }` с изменением БД перед `assert*` в
    Compose-тесте обязан сопровождаться `composeTestRule.waitForIdle()`.
    В DAO/репозиторий-тестах Compose-правила нет — `waitForIdle()`
    не нужен.
11. **Никакого `Thread.sleep` в проверках** — в androidTest ловит
    guard-тест ConventionGuardTest (правило `thread_sleep_in_android_test`).
    Для ожидания условий —
    `waitUntil(timeoutMillis = ...) { ... }` или `waitForIdle()`.
    Единственное исключение — `delay` как **часть сценария**, а не
    ожидание UI: `ExerciseCreateLiveUpdateIntegrationTest` rule'ом
    `SubscriptionTimeoutRule` понижает таймаут подписки до 100 мс
    и выдерживает `delay(300L)` за его пределами — воспроизведение
    окна `WhileSubscribed(5000)` без пятисекундного ожидания.
12. **ViewModel-интеграция — только в существующем тесте.**
    Новые интеграционные ViewModel-тесты **не писать** —
    логика VM покрывается unit-тестами с Fake-репозиторием
    (см. навык `kotlin-testing`, правило 7).
    Существующие тесты с VM в androidTest (`ExercisesLiveUpdateTest`,
    `MainScreenSectionsTest`) обслуживать как есть.
13. **Без `MainDispatcherRule` / Turbine в androidTest.**
    `Turbine` не подключён нигде. `kotlinx-coroutines-test` подключён
    только в unit-тестах `app/src/test/`
    (`app/build.gradle.kts:128`) — в `androidTest/` его нет
    (зависимости `androidTestImplementation` в `app/build.gradle.kts:134-137`).
    В androidTest используется реальный `Dispatchers.Main` + `runBlocking`
    (Room + Compose UI Test работают с ним корректно).
14. **Один `setContent` на тест (sealed v2 API).** Повторный
    `composeTestRule.setContent` в том же тесте бросает
    `IllegalStateException: ... has already set content`. «Второй экран»
    в рамках теста — подмена состояния через `mutableStateOf` внутри
    первого `setContent` (образец — `EntryEditArchivedExerciseTest`:
    свап `currentViewModel` с последующим `waitForIdle`); смена темы/конфигурации —
    разносить по двум тестам (образец — `MainScreenTest`:
    `row_when_dark_theme_then_icon_uses_dark_variant` +
    `row_when_light_theme_then_icon_uses_light_variant`).
15. **`assertExists` / `assertDoesNotExist` — методы
    `SemanticsNodeInteraction`, импорт не нужен.** Top-level импорта
    `androidx.compose.ui.test.assertExists` в v2-артефактах нет
    (unresolved reference) — вызывай метод на receiver:
    `onNodeWithText(...).assertExists()`. Для коллекций нод —
    `assertCountEquals(n)` (top-level extension, импорт обязателен);
    видимость — `assertIsDisplayed`. Не путать: «не displayed» = узел
    есть, но за границами окна (частый случай — нижние опции
    dropdown-меню).

## Запуск тестов

- **Все androidTest**: `make android-test` — запуск
  `./gradlew connectedGithubDebugAndroidTest --console=plain` (задача
  флейвор-квалифицированная: github — дефолт, rustore —
  `connectedRustoreDebugAndroidTest`; голый `connectedDebugAndroidTest`
  не существует — Gradle ответит «ambiguous») + человекочитаемый
  отчёт через `scripts/test_report.py` (тот же скрипт, что и для
  `make test`, — XML из `app/build/outputs/androidTest-results/connected/debug/`).
- **LeakCanary**: `make memory-check` — точечный прогон только
  LeakCanary-регрессии (нужен эмулятор); полный `android-test` её
  исключает (`notClass`); XML из той же директории
  `app/build/outputs/androidTest-results/connected/debug/`.
- **Workflow** (точечный прогон в разработке / полный suite перед
  коммитом / `make emulator-fast`) — канон:
  `.agents/rules/test-execution.md`; шпаргалка команд —
  `references/running-tests.md`.
- **Unit + интеграционные раздельно**: `make test` (JVM),
  `make android-test` (на устройстве). Объединённой цели нет
  (`make test-all` отсутствует).
- Отчёт `test_report.py` запускается **всегда** (Makefile запускает его
  и при упавших тестах — `BUILD_STATUS` берётся отдельно). На выходе —
  `✅ СБОРКА УСПЕШНА` / `❌ ТЕСТЫ ПРОВАЛИЛИСЬ`, статистика, **список
  каждого упавшего теста** (`ClassName::testName`) и per-class таблица.
  Exit code 0 при успехе, 1 при упавших. Подробности —
  `references/running-tests.md`.

### Скриншот-тесты (`:screenshot-tests`)

Сценарии живут в **отдельном** gradle-модуле `:screenshot-tests`, а не
в `app/src/androidTest/`. Правила 1–15 выше применимы и там
(JUnit 4 + v2 Compose API — канон в `ScreenshotsTest`).

Запуск — `make screenshots-ru` / `make screenshots-en` (**не**
`make android-test`; `test_report.py` не вызывается).

**`@After` обязан сбросить БД через `deleteAllData()`** — иначе
`make android-test` упадёт (`EntryListLiveUpdateIntegrationTest`,
воспроизведённый кейс).

Локаль (per-app), окружение прогона (`adb root`, ручной `am instrument`
вместо connected-задачи — AGP удаляет APK вместе с каталогом PNG),
фикстуры, конвенции сценариев (якоря, IME, имена PNG), capture и deps
модуля — отдельный reference: `references/screenshot-tests.md`.

## First 60 seconds (triage template)

Прежде чем писать код, собери факты:

- **Цель**: новые UI-тесты, миграция, flaky failures, покрытие
  экрана / компонента / слоя данных?
- **Факты**:
  - Что тестируем: отдельный Compose-компонент (компонентный тест,
    `createComposeRule`) или целый экран в MainActivity
    (интеграционный, `createAndroidComposeRule<MainActivity>`) или слой
    данных (DAO / Repository)?
  - Нужен ли реальный стейт ViewModel? Если да — реальная VM
    поверх Room in-memory (см. `ExercisesLiveUpdateTest`).
    Если нет — готовый `*ScreenState` через `setContent`.
  - Нужна ли реальная `MainActivity`? Почти всегда нет —
    `createComposeRule()` + реальный `NavHost`-harness
    покрывают навигацию без Activity. С реальной `MainActivity`
    — `EntryListLiveUpdateIntegrationTest`,
    `ExerciseCreateLiveUpdateIntegrationTest`, `RootScreenTest`,
    `MainScreenDetailCardRecreateTest`, `ExercisesCategoriesTabRecreateTest`;
    для `DropdownMenu` в
    компонентном тесте — `createAndroidComposeRule(
    ComponentActivity)` (правило 2).
  - Нужна ли production-БД? Собственный
    `Room.databaseBuilder(context, ..., DATABASE_NAME)` открывают
    `EntryListLiveUpdateIntegrationTest`,
    `ExerciseCreateLiveUpdateIntegrationTest` и `RootScreenTest`;
    `MainScreenDetailCardRecreateTest` пишет в ту же production-БД
    через продакшен-репозиторий процесса (`app.repository`, без
    собственного `databaseBuilder`; `ExercisesCategoriesTabRecreateTest`
    сам БД не открывает — VM читает production-БД приложения
    при старте). Остальные тесты — Room
    in-memory или без БД.

## Routing map (читай нужный reference быстро)

- Анатомия теста, именование, Given/When/Then, JUnit 4 →
  `references/fundamentals.md`
- Compose: селекторы, действия, assertions, `waitForIdle` /
  `waitUntil` / `runOnIdle`, bounds → `references/compose-selectors.md`
- Компонентные UI-тесты: `createComposeRule`, `JetpackMyWorkoutsTheme`,
  готовые `*ScreenState`, NavHost-harness, реальная VM поверх Room in-memory
  → `references/component-testing.md`
- Сквозной сценарий с реальной `MainActivity` (продакшен-DI,
  `WhileSubscribed(5000)`, `ExerciseCreateLiveUpdateIntegrationTest`) →
  `references/activity-integration.md`
- Room DAO / Repository: in-memory, `runBlocking`, `.first()`, CRUD,
  маппинг → `references/room-repository.md`
- Точечный прогон одного класса/метода — `make test-one CLASS=<FQN>
  [METHOD=<имя>]`; полный прогон `make android-test`, отчёт, сырые
  фильтры → `references/running-tests.md`
- Ручная проверка на эмуляторе, `mobile-mcp`, что UI-тесты
  не покрывают → `references/manual-verification.md`
- Поиск иконки упражнения (`testTag` + unmerged-дерево), проверка
  тёмного/светлого варианта по яркости →
  `references/exercise-icon-testing.md`
- Скриншот-сценарии в `:screenshot-tests`: per-app локаль, фикстура
  через production-репозиторий, конвенции сценариев (якоря, IME,
  имена PNG), окружение прогона, capture и запись PNG →
  `references/screenshot-tests.md`
- Полные канонические примеры → `references/EXAMPLE.md`

> Файлы `viewmodel-integration.md`, `alarm-reminder.md` в
> текущей версии skill удалены: ViewModel-интеграция закрыта
> правилом 12, alarm/reminder в проекте пока не реализован.

## Common pitfalls → next best move

| Проблема | Решение |
|---|---|
| `onNodeWithText` не находит строку | Используй `context.getString(R.string.xxx)` — строка может быть в ресурсах, а не хардкодом; проверь, что вызван `setContent` (тема `JetpackMyWorkoutsTheme` — если компонент её использует) |
| `onNodeWithText` падает «Expected at most 1 node» | Строка встречается на экране дважды (на главном экране `workouts_title` — и в TopAppBar, и в подписи bottom-tab): `onAllNodesWithText(...).onFirst().assertIsDisplayed()` (канон — `ScreenshotsTest` в `:screenshot-tests`) |
| Данные вставил, а UI их не видит | После `runBlocking { ... }` в Compose-тесте вызови `composeTestRule.waitForIdle()` |
| `onAllNodesWithContentDescription` без проверки количества | Добавь `.assertCountEquals(n)` — иначе тест проходит при 0 нод |
| `assertIsDisplayed()` падает, хотя нода есть вне экрана | Проверяй позицию через `fetchSemanticsNode().boundsInRoot` или проскролль до ноды (`performScrollToNode(hasText(...))`) |
| `task 'connectedDebugAndroidTest' is ambiguous` | В проекте флейворы (github/rustore) — задача всегда с флейвором: `connectedGithubDebugAndroidTest` (дефолт) / `connectedRustoreDebugAndroidTest`; `make android-test` подставляет сам |
| Тест Room падает «cannot access database on the main thread» | `.allowMainThreadQueries()` при создании in-memory базы |
| `navController.navigate(...)` бросает `IllegalArgumentException: destination not found` | Оберни экран в `NavHost`-harness с заглушкой destination (см. `ExercisesScreenTest.ExercisesScreenWithNavHost`) |
| `navController` нужен снаружи `setContent` | `lateinit var navController; composeTestRule.setContent { rememberNavController().also { navController = it } }` |
| `assertTrue(x is Y)` без проверки sealed перед `as Y` | Сначала `assertTrue(state is Success)`, потом `as` — иначе ClassCastException |
| `onNodeWithText("20")` не находит день в M3 `DatePicker` | В material3 1.4+ номер дня вычищен из семантики ячейки (доступен только локализованный description даты). См. `references/compose-selectors.md` → «M3 DatePicker: семантика дней (material3 1.4+)» (канон) |
| `performClick` на недоступной (disabled) ноде падает | У disabled-ноды нет click-action — паттерн «тап по недоступному → ничего не произошло» не работает. Проверяй `assertIsNotEnabled`, подсчёт disabled-нод или физический тап по координатам через `performTouchInput` |
| `Unresolved reference 'click'` в `performTouchInput` | `click`/`longClick`/`doubleClick` — extension-функции `TouchInjectionScope`, каждой нужен свой импорт: `import androidx.compose.ui.test.click` |
| Нод в диалоге больше, чем ожидал `assertCountEquals` | `onAllNodes(...)` видит форму под диалогом — см. `references/compose-selectors.md` → «M3 DatePicker: семантика дней (material3 1.4+)» (канон) |
| `onAllNodesWithTag` находит 0 нод, хотя тег проставлен | Тег на ноде внутри контейнера с `mergeDescendants = true` (строка списка, кнопка) не виден в merged-дереве — ищи с `useUnmergedTree = true` (канон — `ExerciseIcon` + `MainScreenTest`) |
| Второй `setContent` бросает `IllegalStateException: has already set content` | Sealed v2 API разрешает один `setContent` на тест — подменяй состояние через `mutableStateOf` внутри первого `setContent` (правило 14) |
| `Unresolved reference 'assertExists'` | Top-level импорта нет: `.assertExists()` — метод receiver'а, вызывай без импорта (`onNodeWithText(...).assertExists()`, правило 15); для `onAllNodes*` — `assertCountEquals` |
| Позиционная проверка «что левее/выше» даёт неверные bounds | `onNodeWithText` в merged-дереве возвращает слитую строку целиком (bounds = вся строка, left = 0) — оба сравниваемых узла бери из unmerged-дерева (канон — `MainScreenTest.row_when_icon_assigned_...`) |
| Assert на `FontWeight`/стиль шрифта — `GetTextLayoutResult` не резолвится | В Compose 1.12+ стиль `Text` удалён из семантики — через compose-test не проверить, закрывается превью. См. `references/compose-selectors.md` → «Семантика текста: стиль не проверить» (канон) |
| Тест ждёт «Август – Сентябрь», а в UI «Сентябрь – Август» | Фикстуры с датами строй в порядке прод-контракта (хитмап — по возрастанию): order-dependent вывод (`distinct().joinToString`) рендерит порядок входа. См. `references/component-testing.md` → «Фикстуры с датами» (канон — `ActivityScreenTest.heatmapOf`) |
| `println` в androidTest не виден в выводе gradle, дебажить падение нечем | Брось `AssertionError` с диагностикой (текст/bounds нод) — попадёт в `<failure>` XML-отчёта. См. `references/running-tests.md` → «Диагностика падающего теста» |
| Экранная позиция контента popup'а (`DropdownMenu`) не совпадает с compose-семантикой | `positionInWindow` popup-контента — координаты ВНУТРИ popup-окна, не экрана; абсолютную позицию снимай из accessibility-дерева через UiAutomation: флаг `FLAG_RETRIEVE_INTERACTIVE_WINDOWS` (`android.accessibilityservice`), ручной обход дерева (`node.text == text`, `getBoundsInScreen(Rect())` — out-параметр; `findAccessibilityNodeInfosByText` ненадёжен), опрос с таймаутом (popup прикрепляется к a11y-дереву с лагом). Меряй ПЕРВЫЙ пункт меню — текст n-го пункта на (n−1) пунктов ниже верха окна меню (канон — `ExercisesContextMenuPositionTest`) |
| Позиционный тест меню проходит и на сломанном коде | Лестница `DropdownMenuPositionProvider` у средних/нижних строк флипает меню низом к точке нажатия и маскирует сдвиг якоря — позиционное репро делай long-press'ом по ПЕРВОЙ видимой строке (верх списка), где смещённый якорь детерминированно не проходит margin-проверку (канон — `ExercisesContextMenuPositionTest`) |
| Список в новом тесте класса стартует не с начала | `LazyListState` — rememberSaveable и переживает пересоздание Activity между тестами класса: не завязывайся на порядок items — выбирай строку среди видимых по `min(positionInWindow.y)` с фильтром нулевых bounds (lookahead-узлы LazyColumn за вьюпортом) (канон — `ExercisesContextMenuPositionTest`) |
| Room in-memory в UI-тесте пуст — стандартный каталог не преполняется | Голый `inMemoryDatabaseBuilder` не вешает seed-callback — используй `WorkoutDatabase.createInMemory(context, standardExercises)`; первая эмиссия Room-Flow асинхронна — `waitUntil` до скана строк (канон — `ExercisesContextMenuPositionTest`) |

## Поиск иконки упражнения в UI-тестах

`ExerciseIcon` рисует `Image` с `contentDescription = null` (требование
спеки) — для тестов он помечен тегом `EXERCISE_ICON_TEST_TAG`
(`ui/icons/ExerciseIcon.kt`); поиск — только с `useUnmergedTree = true`.
Проверка тёмного/светлого варианта — `captureToImage()` + яркость
«чернил». Подробности и канонические примеры →
`references/exercise-icon-testing.md`.

## Verification checklist

- [ ] Тест на JUnit 4: импорты из `org.junit.*`, класс аннотирован
      `@RunWith(AndroidJUnit4::class)` (или `Parameterized::class`)
- [ ] `@get:Rule val composeTestRule` — `createComposeRule()` (компонент)
      или `createAndroidComposeRule<MainActivity>()` (экран)
- [ ] Имя метода без обратных кавычек, с маркерами `when_` / `then_`
      (регистр сегментов и префикс-subject — по правилу 3)
- [ ] Комментарии `// Given` / `// When` / `// Then` — в тестах
      со сценарием. В чисто рендер-тестах допустимо `// Given` +
      `// Then` (маркер `// When` опускается)
- [ ] Нет `!!` — `?.`, `?:`, `let`, `checkNotNull`, `assertNotNull`
- [ ] Сообщения `assert` на русском
- [ ] Строки UI через `context.getString(R.string.xxx)`, не хардкод
- [ ] Компонентный тест — готовый `*ScreenState` или реальная VM
      поверх Room in-memory; обёртка в `JetpackMyWorkoutsTheme`
      (по необходимости)
- [ ] Интеграционный тест с БД — Room in-memory с
      `allowMainThreadQueries()`, `database.close()` в `@After`,
      вставки через `runBlocking` + (в Compose-тестах) `waitForIdle()`
- [ ] Нет `Thread.sleep` для ожидания UI — `waitUntil(timeoutMillis = ...)`
      / `waitForIdle()` (ловит guard `thread_sleep_in_android_test`).
      Реальные таймауты сценария — через
      `kotlinx.coroutines.delay`
- [ ] Нет новых интеграционных ViewModel-тестов — логика VM
      покрывается JVM-тестами с Fake-репозиторием (правило 12)
- [ ] Нет `MainDispatcherRule` / `Turbine` / `kotlinx-coroutines-test`
      в androidTest — реальный `Dispatchers.Main` + `runBlocking`
      (правило 13)
- [ ] Файлы в `app/src/androidTest/` зеркалят структуру `app/src/main/`
- [ ] Имя класса оканчивается на `Test` (или `UiTest` / `IntegrationTest` /
      `InstrumentedTest`)
- [ ] Поиск по `testTag` (иконки упражнений) — только с
      `useUnmergedTree = true`; один `setContent` на тест
- [ ] Запуск — `make android-test` (без leak-теста) и `make memory-check`
      (обязателен перед релизом и при изменениях в `ui/screens/root/`
      или других потенциально leak-ёмких местах), все зелёные; повторные
      прогоны ради чтения отчёта запрещены
      (см. `.agents/rules/test-execution.md`)

## References

- `references/fundamentals.md`
- `references/compose-selectors.md`
- `references/component-testing.md`
- `references/activity-integration.md`
- `references/room-repository.md`
- `references/exercise-icon-testing.md`
- `references/running-tests.md`
- `references/manual-verification.md`
- `references/screenshot-tests.md`
- `references/EXAMPLE.md`
