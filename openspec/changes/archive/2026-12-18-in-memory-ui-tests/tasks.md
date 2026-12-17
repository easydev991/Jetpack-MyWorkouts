# Tasks

## 1. Раннер и переключение (TDD)

- [x] 1.1 Падающий smoke-тест `InMemoryDatabaseSmokeTest` (androidTest,
  TDD-гвард): остаточный файл БД удаляется внешним правилом ДО
  запуска Activity (`RuleChain.outerRule` с
  `deleteDatabase(WorkoutDatabase.DATABASE_NAME)` вокруг
  `createAndroidComposeRule`; паттерн tearDown `WorkoutDatabaseTest`,
  но не в `@Before` — compose-правило запускает Activity в своём
  `before()`, раньше `@Before`, и на дефолтном раннере приложение
  успевает создать файл: его удаление в `@Before` самого теста делало
  бы ассерт зелёным — SQLite не пересоздаёт главный файл из уже
  открытого fd). После запуска тест ждёт загрузки экрана
  (`composeTestRule.waitUntil` по контенту — фактическое открытие БД,
  иначе красный прогон недетерминирован: файл мог не успеть
  создаться) и проверяет отсутствие файла
  `context.getDatabasePath(WorkoutDatabase.DATABASE_NAME)`.
  Остаточный файл красного прогона не сломает зелёный прогон 1.2 —
  правило удаляет его до запуска Activity.
  Прогон `make test-one CLASS=...InMemoryDatabaseSmokeTest` на
  дефолтном раннере — тест падает (файл существует).
  Сброс данных репозитория в правиле — только под тестовым раннером
  (`useInMemoryDatabase`): на дефолтном обращение к репозиторию
  открыло бы файловую БД до `deleteDatabase`, и красный прогон исчез
  бы (Activity переиспользовала бы соединение к отвязанному inode).
  Красный прогон валиден в одиночном `test-one`: в полной сюите без
  orchestrator на дефолтном раннере возможен ложный зелёный —
  отработавшие алфавитно раньше классы (`Entry*`) уже держат открытую
  файловую БД, главный файл по пути не пересоздаётся.
- [x] 1.2 `MyWorkoutsTestRunner : AndroidJUnitRunner`
  (`app/src/androidTest/java/com/myworkouts/`): флаг
  `useInMemoryDatabase = true` до `super.callApplicationOnCreate`;
  internal-флаг + KDoc на `MyWorkoutsApplication`; ветвление в lazy
  `database` на `WorkoutDatabaseFactory.createInMemory(this,
  standardList)`; регистрация `testInstrumentationRunner` в
  `app/build.gradle.kts` (общий `defaultConfig` — оба flavor). Прогон
  `test-one` того же класса — зелёный (остаточный файл красного
  прогона 1.1 удалён правилом до запуска Activity).
- [x] 1.3 Прогон образца сида `MainScreenDetailCardRecreateTest` и
  `RootScreenTest` (уже на `app.repository`) точечным `test-one` —
  зелёные на in-memory (переключение прозрачно для готовых классов).

## 2. Перевод сидов `*LiveUpdate*` (D3)

- [x] 2.1 `EntryListLiveUpdateIntegrationTest`: хелпер вставки — через
  `(applicationContext as MyWorkoutsApplication).repository`, второй
  файловый инстанс (`Room.databaseBuilder` + свой репозиторий)
  удалён. Прогон `test-one` — зелёный.
- [x] 2.2 `ExerciseCreateLiveUpdateIntegrationTest`: то же.
  Прогон `test-one` — зелёный.

## 3. Полный стек на in-memory

- [x] 3.1 Точечные прогоны остальных классов полного стека
  (`EntryDetailScreenTest`, `ExerciseDetailScreenTest`,
  `ExerciseDetailTapNavigationTest`, `ExercisePickerScreenTest`,
  `ExercisesCategoriesTabRecreateTest`, `ExercisesCategoriesTabTest`,
  `LauncherShortcutTest`, `MainScreenSectionsTest`) — `test-one`,
  зелёные.
- [x] 3.2 Полный `make android-test FLAVOR=github` — один прогон,
  зелёный (13 классов полного стека + экран-scoped без регрессий).

## 4. Документация агента (design D9)

- [x] 4.1 `.agents/skills/kotlin-ui-testing/SKILL.md` — буллет
  «Интеграционные тесты» в Overview: описание полного стека на
  in-memory БД приложения через тестовый раннер (вместо
  «production-DI» на файловой БД), актуальный состав классов;
  сверить «Запуск тестов» и `references/activity-integration.md`,
  `references/room-repository.md`, `references/EXAMPLE.md`
  (упоминания `deleteAllData`/сидов файловой БД; в EXAMPLE.md — разбор
  «исключения из правила in-memory» с `Room.databaseBuilder(...
  DATABASE_NAME)`) — обновить по факту.
- [x] 4.2 `AGENTS.md` (раздел Tests) — предложение об androidTest
  полного стека на in-memory БД (тестовый раннер), файловые
  data-layer фикстуры отдельно; grep по `.agents/rules/` и
  `.agents/skills/` на остальные описания подхода — править только
  фактические упоминания. Проверка: `make lint` (markdownlint)
  зелёный.

## 5. Гейты

- [x] 5.1 `make format && make lint && make test` — зелёные (detekt
  `maxIssues: 0`; прог-код — флаг+ветвление без новых зависимостей).
- [x] 5.2 `make memory-check` — `MemoryLeakRegressionTest` зелёный на
  in-memory.
- [x] 5.3 `make android-test FLAVOR=rustore` — один прогон, зелёный
  (D7: раннер действует на оба flavor без настройки).
- [x] 5.4 `openspec validate --strict` — 0 ошибок.

## Workflow follow-up

- Ревью-воркфлоу по правилам проекта, затем архивация
  (`openspec-archive-change`, спеки синхронизируются).
